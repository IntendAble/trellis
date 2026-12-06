import XCTest
import TrellisDomain
@testable import Trellis

/// Typed text is never lost, and no editor is left open without focus (final review I-1, I-2, M-1).
@MainActor
final class OpenEditorTests: XCTestCase {
    func test_commitOpenEditors_savesDraftTitleAndNotes() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()

        model.beginEditingTitle(a)
        model.updateEditingTitle("A renamed")
        model.commitOpenEditors()
        XCTAssertEqual(fixture.store.tree.task(a)?.title, "A renamed")
        XCTAssertNil(model.editingTitleID)

        model.toggleNotesEditor(b)
        model.updateNotes("Remember this")
        model.commitOpenEditors()
        XCTAssertEqual(fixture.store.tree.task(b)?.notes, "Remember this")
        XCTAssertNil(model.notesEditorID)

        model.beginRootDraft()
        model.updateDraft("Typed")
        model.commitOpenEditors()
        XCTAssertNil(model.draft)
        XCTAssertTrue(fixture.store.tree.allTasks.contains { $0.title == "Typed" })
        XCTAssertFalse(model.isEditingText)
    }

    func test_startingAnotherEditor_keepsTypedWork() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let model = fixture.makeModel()
        model.beginEditingTitle(a)
        model.updateEditingTitle("A edited")
        model.beginRootDraft()                                   // ⌘N during a rename
        XCTAssertEqual(fixture.store.tree.task(a)?.title, "A edited")
        model.updateDraft("Draft text")
        model.beginEditingTitle(a)                               // double-click while drafting
        XCTAssertTrue(fixture.store.tree.allTasks.contains { $0.title == "Draft text" })
        XCTAssertEqual(model.editingTitleText, "A edited")
    }

    func test_popoverDidClose_closesNotesAfterSaving() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let model = fixture.makeModel()
        model.toggleNotesEditor(a)
        model.updateNotes("Saved on close")
        model.popoverDidClose()
        XCTAssertNil(model.notesEditorID)
        XCTAssertEqual(fixture.store.tree.task(a)?.notes, "Saved on close")
        XCTAssertFalse(model.isEditingText)
    }

    func test_collapsingDraftParent_commitsDraft() async throws {
        let fixture = await StoreFixture()
        let p = await fixture.add("P")
        let model = fixture.makeModel()
        model.beginSubtaskDraft(under: p)
        model.updateDraft("Child")
        model.setExpanded(p, false)
        XCTAssertNil(model.draft)
        XCTAssertEqual(fixture.store.tree.children(of: p).map(\.title), ["Child"])
    }

    func test_terminate_savesOpenEditorsBeforeWaiting() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        await fixture.store.persistenceIdle()
        let model = fixture.makeModel()
        model.toggleNotesEditor(a)
        model.updateNotes("Typed before quitting")

        let delegate = AppDelegate()
        delegate.store = fixture.store
        delegate.listModel = model
        let finished = expectation(description: "termination continues")
        let repository = fixture.repository
        delegate.finishPendingWrites {
            XCTAssertEqual(repository.storedTasks.first?.notes, "Typed before quitting")
            finished.fulfill()
        }
        await fulfillment(of: [finished], timeout: 5)
    }

    func test_terminate_savesCategoryNameBeingTypedInSettings() async throws {
        let fixture = await StoreFixture()
        let settings = CategoriesSettingsModel(store: fixture.store)
        let work = try XCTUnwrap(fixture.store.catalog.ordered.first { $0.name == "Work" })
        settings.editName(work.id, "Office")

        let delegate = AppDelegate()
        delegate.store = fixture.store
        let finished = expectation(description: "termination continues")
        let repository = fixture.repository
        delegate.finishPendingWrites {
            XCTAssertTrue(repository.storedCategories.contains { $0.name == "Office" })
            finished.fulfill()
        }
        await fulfillment(of: [finished], timeout: 5)
        _ = settings
    }

    func test_dropGap_usesNearestRealizedRow() {
        // Rows 0–9 scrolled away (no frames); rows 10–12 realized at y 0, 28, 56.
        let frames: [Int: CGRect] = [
            10: CGRect(x: 0, y: 0, width: 360, height: 28),
            11: CGRect(x: 0, y: 28, width: 360, height: 28),
            12: CGRect(x: 0, y: 56, width: 360, height: 28),
        ]
        XCTAssertEqual(DropGeometry.gap(forY: 30, frames: frames, rowCount: 20), 11)   // upper half of row 11
        XCTAssertEqual(DropGeometry.gap(forY: 50, frames: frames, rowCount: 20), 12)   // lower half of row 11
        XCTAssertEqual(DropGeometry.gap(forY: 200, frames: frames, rowCount: 20), 13)  // below last realized row
        XCTAssertEqual(DropGeometry.gap(forY: -10, frames: frames, rowCount: 20), 10)  // above first realized row
        XCTAssertEqual(DropGeometry.gap(forY: 10, frames: [:], rowCount: 0), 0)
        XCTAssertEqual(DropGeometry.indicatorY(gap: 12, frames: frames), 56)
        XCTAssertEqual(DropGeometry.indicatorY(gap: 10, frames: frames), 0)
    }
}

/// Keyboard focus has one owner: the model says where it belongs, the list view applies it.
@MainActor
final class FocusTargetTests: XCTestCase {
    func test_focusTarget_followsWhatIsBeingEdited() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let model = fixture.makeModel()
        XCTAssertEqual(model.focusTarget, .list)
        model.beginRootDraft()                                   // ⌘N, including from an empty list
        guard case .draft = model.focusTarget else { return XCTFail("expected draft focus") }
        model.beginEditingTitle(a)
        XCTAssertEqual(model.focusTarget, .title(a))
        model.toggleNotesEditor(a)
        XCTAssertEqual(model.focusTarget, .notes(a))
        model.closeNotesEditor()
        XCTAssertEqual(model.focusTarget, .list)
    }
}

@MainActor
final class DraftFocusTests: XCTestCase {
    /// After Return, the next empty draft is a new focus target, so typing continues without a click.
    func test_commitDraft_nextDraftIsNewFocusTarget() async throws {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.beginRootDraft()
        let first = model.focusTarget
        model.updateDraft("Groceries")
        model.commitDraft()
        let second = model.focusTarget
        guard case .draft = second else { return XCTFail("expected draft focus after Return") }
        XCTAssertNotEqual(first, second)
    }
}
