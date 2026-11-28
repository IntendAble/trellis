import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class TaskListKeyboardTests: XCTestCase {
    func test_key_tabAndSpace_ignoredWhileTextFieldFocused() async throws {
        let fixture = await StoreFixture()
        await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.select(b)
        let before = fixture.store.tree
        XCTAssertFalse(model.handle(.tab, textFieldFocused: true))
        XCTAssertFalse(model.handle(.space, textFieldFocused: true))
        XCTAssertFalse(model.handle(.delete, textFieldFocused: true))
        XCTAssertFalse(model.handle(.returnKey, textFieldFocused: true))
        XCTAssertFalse(model.handle(.undo, textFieldFocused: true))
        XCTAssertEqual(fixture.store.tree, before)
    }

    func test_key_tabIndents_shiftTabOutdents() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.select(b)
        XCTAssertTrue(model.handle(.tab, textFieldFocused: false))
        XCTAssertEqual(fixture.store.tree.task(b)?.parentID, a)
        XCTAssertTrue(model.handle(.shiftTab, textFieldFocused: false))
        XCTAssertNil(fixture.store.tree.task(b)?.parentID)
        XCTAssertTrue(model.handle(.space, textFieldFocused: false))
        XCTAssertEqual(fixture.store.tree.task(b)?.isCompleted, true)
    }

    func test_key_leftOnChild_selectsParent_rightExpands() async throws {
        let fixture = await StoreFixture()
        let p = await fixture.add("P")
        let c = await fixture.add("C", under: p)
        let model = fixture.makeModel()
        model.select(p)
        XCTAssertTrue(model.handle(.right, textFieldFocused: false))
        XCTAssertTrue(model.expanded.contains(p))
        model.select(c)
        XCTAssertTrue(model.handle(.left, textFieldFocused: false))
        XCTAssertEqual(model.selection, p)
        XCTAssertTrue(model.handle(.left, textFieldFocused: false))
        XCTAssertFalse(model.expanded.contains(p))
        XCTAssertTrue(model.handle(.down, textFieldFocused: false))
    }

    func test_key_escape_cancelsInOrder_thenReturnsFalse() async throws {
        let fixture = await StoreFixture()
        let p = await fixture.add("P")
        await fixture.add("C", under: p)
        let model = fixture.makeModel()
        model.requestDelete(p)
        model.beginEditingTitle(p)
        XCTAssertTrue(model.handle(.escape, textFieldFocused: true))
        XCTAssertNil(model.pendingDelete)
        XCTAssertEqual(model.editingTitleID, p)
        XCTAssertTrue(model.handle(.escape, textFieldFocused: true))
        XCTAssertNil(model.editingTitleID)
        model.beginRootDraft()
        XCTAssertTrue(model.handle(.escape, textFieldFocused: true))
        XCTAssertNil(model.draft)
        XCTAssertFalse(model.handle(.escape, textFieldFocused: false))
    }

    func test_key_return_confirmsPendingDelete() async throws {
        let fixture = await StoreFixture()
        let p = await fixture.add("P")
        await fixture.add("C", under: p)
        let a = await fixture.add("A")
        let model = fixture.makeModel()
        model.select(p)
        XCTAssertTrue(model.handle(.delete, textFieldFocused: false))
        XCTAssertNotNil(model.pendingDelete)
        XCTAssertTrue(model.handle(.returnKey, textFieldFocused: false))
        XCTAssertNil(fixture.store.tree.task(p))
        model.select(a)
        XCTAssertTrue(model.handle(.returnKey, textFieldFocused: false))
        XCTAssertEqual(model.editingTitleID, a)
    }

    func test_key_newTaskAndSubtask() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let model = fixture.makeModel()
        XCTAssertFalse(model.handle(.newSubtask, textFieldFocused: false))   // nothing selected
        XCTAssertTrue(model.handle(.newTask, textFieldFocused: true))
        XCTAssertEqual(model.draft?.parentID, nil)
        model.select(a)
        XCTAssertTrue(model.handle(.newSubtask, textFieldFocused: false))
        XCTAssertEqual(model.draft?.parentID, a)
    }
}

@MainActor
final class TaskListKeyboardFeedbackTests: XCTestCase {
    func test_escape_onDraftWithText_savesIt() async throws {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.beginRootDraft()
        model.updateDraft("Milk")
        XCTAssertTrue(model.handle(.escape, textFieldFocused: true))
        XCTAssertNil(model.draft)
        XCTAssertEqual(fixture.store.tree.allTasks.map(\.title), ["Milk"])
    }

    func test_key_toggleNotes_opensAndClosesForSelection() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let model = fixture.makeModel()
        XCTAssertFalse(model.handle(.toggleNotes, textFieldFocused: false))   // nothing selected
        model.select(a)
        XCTAssertTrue(model.handle(.toggleNotes, textFieldFocused: false))
        XCTAssertEqual(model.notesEditorID, a)
        XCTAssertTrue(model.handle(.toggleNotes, textFieldFocused: true))     // ⌘I closes even while typing notes
        XCTAssertNil(model.notesEditorID)
    }
}

@MainActor
final class TaskListMoveKeyTests: XCTestCase {
    func test_key_moveUpDown_reordersAmongSiblings() async throws {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let c = await fixture.add("C")
        let model = fixture.makeModel()
        model.select(c)
        XCTAssertTrue(model.handle(.moveUp, textFieldFocused: false))
        XCTAssertEqual(fixture.store.tree.children(of: nil).map(\.id), [a, c, b])
        XCTAssertTrue(model.handle(.moveUp, textFieldFocused: false))
        XCTAssertEqual(fixture.store.tree.children(of: nil).map(\.id), [c, a, b])
        XCTAssertTrue(model.handle(.moveUp, textFieldFocused: false))         // already first: no change
        XCTAssertEqual(fixture.store.tree.children(of: nil).map(\.id), [c, a, b])
        XCTAssertTrue(model.handle(.moveDown, textFieldFocused: false))
        XCTAssertEqual(fixture.store.tree.children(of: nil).map(\.id), [a, c, b])
        XCTAssertEqual(model.selection, c)
        XCTAssertFalse(model.handle(.moveDown, textFieldFocused: true))       // typing: ignored
    }
}
