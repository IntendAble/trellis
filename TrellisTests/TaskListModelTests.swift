import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class TaskListModelTests: XCTestCase {
    func test_expansion_referencingDeletedTasks_isPrunedOnSave() async throws {
        let fixture = await StoreFixture()
        let live = await fixture.add("Live")
        await fixture.add("Child", under: live)
        let deleted = UUID()
        ExpansionStore(defaults: fixture.defaults).save([deleted])
        let model = fixture.makeModel()
        XCTAssertEqual(model.rows.count, 1)                     // unknown id ignored, no crash
        model.toggleExpanded(live)
        XCTAssertEqual(ExpansionStore(defaults: fixture.defaults).load(), [live])
    }

    func test_rows_respectExpansion() async throws {
        let fixture = await StoreFixture()
        let p = await fixture.add("P")
        let c = await fixture.add("C", under: p)
        let model = fixture.makeModel()
        XCTAssertEqual(model.rows.map(\.id), [p])
        model.toggleExpanded(p)
        XCTAssertEqual(model.rows.map(\.id), [p, c])
        model.setExpanded(p, false)
        XCTAssertEqual(model.rows.map(\.id), [p])
    }

    func test_expansion_persistsAcrossModels() async throws {
        let fixture = await StoreFixture()
        let p = await fixture.add("P")
        await fixture.add("C", under: p)
        fixture.makeModel().setExpanded(p, true)
        XCTAssertTrue(fixture.makeModel().expanded.contains(p))
        XCTAssertEqual(fixture.makeModel().rows.count, 2)
    }

    func test_moveSelection_downUpAndClamps() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let c = await fixture.add("C")
        let model = fixture.makeModel()
        XCTAssertNil(model.selection)
        model.moveSelection(by: 1)
        XCTAssertEqual(model.selection, a)
        model.moveSelection(by: 1)
        model.moveSelection(by: 1)
        model.moveSelection(by: 1)
        XCTAssertEqual(model.selection, c)
        model.moveSelection(by: -1)
        XCTAssertEqual(model.selection, b)
        model.moveSelection(by: -5)
        XCTAssertEqual(model.selection, a)
        model.select(nil)
        model.moveSelection(by: -1)
        XCTAssertEqual(model.selection, c)
    }
}

@MainActor
final class TaskListDraftTests: XCTestCase {
    func test_rootDraft_commitCreatesTaskAndStartsNextDraft() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Existing")
        let model = fixture.makeModel()
        model.beginRootDraft()
        model.updateDraft("  Buy\nmilk ")
        model.commitDraft()
        XCTAssertEqual(model.rows.map(\.task.title), ["Existing", "Buy milk"])
        XCTAssertEqual(model.selection, model.rows.last?.id)
        XCTAssertEqual(model.draft, TaskListModel.Draft(parentID: nil, text: ""))
        XCTAssertEqual(model.draftRowIndex, 2)
    }

    func test_subtaskDraft_expandsParentAndCreatesChild() async throws {
        let fixture = await StoreFixture()
        let p = await fixture.add("P")
        let model = fixture.makeModel()
        model.beginSubtaskDraft(under: p)
        XCTAssertTrue(model.expanded.contains(p))
        model.updateDraft("Child")
        model.commitDraft()
        XCTAssertEqual(fixture.store.tree.children(of: p).map(\.title), ["Child"])
        XCTAssertEqual(model.draft?.parentID, p)
    }

    func test_subtaskDraft_underLevel4_isNotStarted() async throws {
        let fixture = await StoreFixture()
        let l1 = await fixture.add("L1")
        let l2 = await fixture.add("L2", under: l1)
        let l3 = await fixture.add("L3", under: l2)
        let l4 = await fixture.add("L4", under: l3)
        let model = fixture.makeModel()
        model.beginSubtaskDraft(under: l4)
        XCTAssertNil(model.draft)
    }

    func test_draft_emptyCommit_cancelsWithoutCreatingOrError() async throws {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.beginRootDraft()
        model.updateDraft("   ")
        model.commitDraft()
        XCTAssertNil(model.draft)
        XCTAssertTrue(fixture.store.tree.allTasks.isEmpty)
        XCTAssertNil(fixture.store.lastError)
    }

    func test_draftRowIndex_followsParentsLastVisibleDescendant() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let a1 = await fixture.add("A1", under: a)
        await fixture.add("A1x", under: a1)
        await fixture.add("B")
        let model = fixture.makeModel()
        model.setExpanded(a, true)
        model.setExpanded(a1, true)
        model.beginSubtaskDraft(under: a)
        XCTAssertEqual(model.draftRowIndex, 3)                  // after A, A1, A1x; before B
        model.cancelDraft()
        XCTAssertNil(model.draftRowIndex)
    }

    func test_commitTitle_whitespace_revertsSilently() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("Keep")
        let model = fixture.makeModel()
        model.beginEditingTitle(a)
        XCTAssertEqual(model.editingTitleID, a)
        model.commitTitle(a, "  \n ")
        XCTAssertNil(model.editingTitleID)
        XCTAssertEqual(fixture.store.tree.task(a)?.title, "Keep")
        XCTAssertNil(fixture.store.lastError)
    }

    func test_commitTitle_renamesAndEndsEditing() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("Old")
        let model = fixture.makeModel()
        model.beginEditingTitle(a)
        model.commitTitle(a, "New")
        XCTAssertNil(model.editingTitleID)
        XCTAssertEqual(fixture.store.tree.task(a)?.title, "New")
        XCTAssertEqual(model.selection, a)
    }

    func test_commitNotes_unchanged_isNoOp() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let model = fixture.makeModel()
        model.commitNotes(a, "Some notes")
        XCTAssertEqual(fixture.store.tree.task(a)?.notes, "Some notes")
        await fixture.store.persistenceIdle()
        let applies = fixture.repository.applyCount
        model.commitNotes(a, "Some notes")
        await fixture.store.persistenceIdle()
        XCTAssertEqual(fixture.repository.applyCount, applies)
        model.toggleNotesEditor(a)
        XCTAssertEqual(model.notesEditorID, a)
        model.toggleNotesEditor(a)
        XCTAssertNil(model.notesEditorID)
    }
}
