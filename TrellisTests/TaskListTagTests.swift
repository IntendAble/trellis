import XCTest
import TrellisDomain
@testable import Trellis

/// `#Name` in a title sets the category (BC-CAT-3).
@MainActor
final class TaskListTagTests: XCTestCase {
    private func category(_ name: String, in fixture: StoreFixture) throws -> TrellisDomain.Category {
        try XCTUnwrap(fixture.store.catalog.ordered.first { $0.name == name })
    }

    private func task(_ title: String, in fixture: StoreFixture) -> TaskItem? {
        fixture.store.tree.allTasks.first { $0.title == title }
    }

    func test_draftWithTag_getsCategory_overParentAndFilter() async throws {
        let fixture = await StoreFixture()
        let personal = try category("Personal", in: fixture)
        let ideas = try category("Ideas", in: fixture)
        let work = try category("Work", in: fixture)
        let parent = await fixture.add("Parent")
        let model = fixture.makeModel()
        model.setCategory(parent, personal.id)
        model.setCategoryFilter(.category(ideas.id))
        model.beginSubtaskDraft(under: parent)
        model.updateDraft("Sub #work")
        model.finishDraft()
        XCTAssertEqual(task("Sub", in: fixture)?.categoryID, work.id)
        model.beginRootDraft()
        model.updateDraft("Root #work")
        model.finishDraft()
        XCTAssertEqual(task("Root", in: fixture)?.categoryID, work.id)
    }

    func test_renameWithTag_setsTaskAndSubtasks_oneUndoStep() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let parent = await fixture.add("Parent")
        let child = await fixture.add("Child", under: parent)
        let model = fixture.makeModel()
        model.beginEditingTitle(parent)
        model.commitTitle(parent, "Plan #work")
        XCTAssertEqual(fixture.store.tree.task(parent)?.title, "Plan")
        XCTAssertEqual(fixture.store.tree.task(parent)?.categoryID, work.id)
        XCTAssertEqual(fixture.store.tree.task(child)?.categoryID, work.id)
        model.undo()
        XCTAssertEqual(fixture.store.tree.task(parent)?.title, "Parent")
        XCTAssertNil(fixture.store.tree.task(parent)?.categoryID)
        XCTAssertNil(fixture.store.tree.task(child)?.categoryID)
    }

    func test_renameSameTitlePlusTag_stillSetsCategory() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let id = await fixture.add("Milk")
        let model = fixture.makeModel()
        model.beginEditingTitle(id)
        model.commitTitle(id, "Milk #work")
        XCTAssertEqual(fixture.store.tree.task(id)?.title, "Milk")
        XCTAssertEqual(fixture.store.tree.task(id)?.categoryID, work.id)
    }

    func test_tagForDeletedCategory_keepsTextAsTyped() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        fixture.store.deleteCategory(work.id)
        let model = fixture.makeModel()
        model.beginRootDraft()
        model.updateDraft("X #Work")
        model.finishDraft()
        XCTAssertEqual(task("X #Work", in: fixture)?.categoryID, nil)
        XCTAssertNotNil(task("X #Work", in: fixture))
    }

    func test_tagSuggestions_followDraftText_andAcceptCompletes() async throws {
        let fixture = await StoreFixture()
        let work = try category("Work", in: fixture)
        let model = fixture.makeModel()
        model.beginRootDraft()
        model.updateDraft("Buy #wo")
        XCTAssertEqual(model.tagSuggestions.map(\.id), [work.id])
        model.acceptTagSuggestion(work)
        XCTAssertEqual(model.draft?.text, "Buy #Work ")
        XCTAssertEqual(model.tagSuggestions, [])
    }

    func test_tagSuggestions_followEditingTitle_tabAcceptsFirst() async throws {
        let fixture = await StoreFixture()
        let id = await fixture.add("Task")
        let model = fixture.makeModel()
        model.beginEditingTitle(id)
        model.updateEditingTitle("Task #p")
        XCTAssertEqual(model.tagSuggestions.map(\.name), ["Personal", "Projects"])
        XCTAssertTrue(model.acceptFirstTagSuggestion())
        XCTAssertEqual(model.editingTitleText, "Task #Personal ")
    }

    func test_acceptFirstTagSuggestion_noSuggestions_returnsFalse() async throws {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        XCTAssertFalse(model.acceptFirstTagSuggestion(), "nothing being typed")
        model.beginRootDraft()
        model.updateDraft("Plain text")
        XCTAssertFalse(model.acceptFirstTagSuggestion())
        XCTAssertEqual(model.draft?.text, "Plain text")
    }

    func test_rename_tagAlreadyInOldTitle_isLeftAlone() async throws {
        let fixture = await StoreFixture()
        let id = await fixture.add("Lern #Ideas")       // typed as text when Ideas didn't exist, kept as typed
        let child = await fixture.add("Child", under: id)
        let model = fixture.makeModel()
        model.beginEditingTitle(id)
        model.commitTitle(id, "Learn #Ideas")
        XCTAssertEqual(fixture.store.tree.task(id)?.title, "Learn #Ideas")
        XCTAssertNil(fixture.store.tree.task(id)?.categoryID)
        XCTAssertNil(fixture.store.tree.task(child)?.categoryID)
        model.beginEditingTitle(id)
        model.commitTitle(id, "Learn #Ideas #work")   // a new tag still applies
        XCTAssertEqual(fixture.store.tree.task(id)?.title, "Learn #Ideas")
        XCTAssertEqual(fixture.store.tree.task(id)?.categoryID, try category("Work", in: fixture).id)
    }
}
