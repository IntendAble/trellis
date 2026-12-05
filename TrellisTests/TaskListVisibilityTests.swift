import XCTest
import TrellisDomain
@testable import Trellis

/// Pinning and hiding through the list model (BC-PIN-1, BC-HIDE-1/2).
@MainActor
final class TaskListVisibilityTests: XCTestCase {
    func test_pin_addsToPinnedRowsWithBreadcrumb_andIsUndoable() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("Work")
        let child = await fixture.add("Send invoice", under: parent)
        let model = fixture.makeModel()
        model.setPinned(child, true)
        XCTAssertEqual(model.pinnedRows.map(\.id), [child])
        XCTAssertEqual(model.pinnedRows.first?.breadcrumb, ["Work"])
        model.undo()
        XCTAssertTrue(model.pinnedRows.isEmpty)
    }

    func test_pin_sameValue_recordsNoUndo() async {
        let fixture = await StoreFixture()
        let task = await fixture.add("A")
        let model = fixture.makeModel()
        model.setPinned(task, true)
        model.setPinned(task, true)
        model.undo()
        XCTAssertNil(fixture.store.tree.task(task)?.pinnedAt)
        XCTAssertNotNil(fixture.store.tree.task(task), "one undo step undid the pin, not the create")
    }

    func test_hide_removesBranchFromRowsAndPinned_listsInHidden() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("Old ideas")
        let child = await fixture.add("Child", under: parent)
        let other = await fixture.add("Other")
        let model = fixture.makeModel()
        model.setExpanded(parent, true)
        model.setPinned(child, true)
        model.hide(parent)
        XCTAssertEqual(model.rows.map(\.id), [other])
        XCTAssertTrue(model.pinnedRows.isEmpty)
        XCTAssertEqual(model.hiddenRows.map(\.id), [parent])
        model.undo()
        XCTAssertEqual(model.rows.map(\.id), [parent, child, other])
    }

    func test_hide_selectedTask_movesSelectionToNextVisible() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let c = await fixture.add("C")
        let model = fixture.makeModel()
        model.select(b)
        model.hide(b)
        XCTAssertEqual(model.selection, c)
        model.hide(c)
        XCTAssertEqual(model.selection, a)
    }

    func test_hide_parentOfSelected_movesSelectionOffBranch() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("P")
        let child = await fixture.add("C", under: parent)
        let next = await fixture.add("Next")
        let model = fixture.makeModel()
        model.setExpanded(parent, true)
        model.select(child)
        model.hide(parent)
        XCTAssertEqual(model.selection, next)
    }

    func test_hide_commitsOpenNotesAndClosesDueEditor() async {
        let fixture = await StoreFixture()
        let task = await fixture.add("A")
        let model = fixture.makeModel()
        model.toggleNotesEditor(task)
        model.updateNotes("typed")
        model.dueEditorID = task
        model.hide(task)
        XCTAssertEqual(fixture.store.tree.task(task)?.notes, "typed")
        XCTAssertNil(model.notesEditorID)
        XCTAssertNil(model.dueEditorID)
        XCTAssertNotNil(fixture.store.tree.task(task)?.hiddenAt)
    }

    func test_restore_returnsTaskToRows_keepsIndependentlyHiddenChild() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("P")
        let child = await fixture.add("C", under: parent)
        let model = fixture.makeModel()
        model.setExpanded(parent, true)
        model.hide(child)
        model.hide(parent)
        model.restore(parent)
        XCTAssertEqual(model.rows.map(\.id), [parent])
        XCTAssertEqual(model.hiddenRows.map(\.id), [child])
        XCTAssertEqual(model.hiddenRows.first?.breadcrumb, ["P"])
    }

    func test_hiddenCount_countsOwnHiddenOnly() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("P")
        await fixture.add("C", under: parent)
        await fixture.add("Q")
        let model = fixture.makeModel()
        XCTAssertEqual(model.hiddenCount, 0)
        model.hide(parent)
        XCTAssertEqual(model.hiddenCount, 1)
    }

    func test_showHidden_escapeReturnsToList() async {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.showHidden()
        XCTAssertTrue(model.isShowingHidden)
        XCTAssertTrue(model.handle(.escape, textFieldFocused: false))
        XCTAssertFalse(model.isShowingHidden)
        XCTAssertFalse(model.handle(.escape, textFieldFocused: false))
    }

    func test_showHidden_newTaskLeavesHiddenArea() async {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.showHidden()
        _ = model.handle(.newTask, textFieldFocused: false)
        XCTAssertFalse(model.isShowingHidden)
        XCTAssertNotNil(model.draft)
    }

    func test_showHidden_rowKeysIgnored() async {
        let fixture = await StoreFixture()
        let task = await fixture.add("A")
        let model = fixture.makeModel()
        model.select(task)
        model.showHidden()
        for command: TaskListModel.KeyCommand in [.space, .delete, .editDue, .toggleNotes, .returnKey, .tab, .newSubtask] {
            XCTAssertFalse(model.handle(command, textFieldFocused: false), "\(command)")
        }
        XCTAssertEqual(fixture.store.tree.task(task)?.isCompleted, false)
        XCTAssertNotNil(fixture.store.tree.task(task))
        XCTAssertNil(model.dueEditorID)
        XCTAssertNil(model.notesEditorID)
        XCTAssertNil(model.editingTitleID)
        XCTAssertNil(model.draft)
    }

    func test_popoverClose_returnsToList() async {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.showHidden()
        model.popoverDidClose()
        XCTAssertFalse(model.isShowingHidden)
    }

    func test_showHidden_commitsOpenEditors() async {
        let fixture = await StoreFixture()
        let model = fixture.makeModel()
        model.beginRootDraft()
        model.updateDraft("Typed")
        model.showHidden()
        XCTAssertNil(model.draft)
        XCTAssertEqual(fixture.store.tree.allTasks.map(\.title), ["Typed"])
    }

    // MARK: - Review fixes

    func test_redoHide_selectedTask_clearsSelectionAndEditors() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.hide(b)
        model.undo()
        model.select(b)
        model.redo()
        XCTAssertNotEqual(model.selection, b)
        XCTAssertFalse(model.handle(.space, textFieldFocused: false) && fixture.store.tree.task(b)?.isCompleted == true)
        XCTAssertEqual(fixture.store.tree.task(b)?.isCompleted, false)
        _ = a
    }

    func test_undoRestore_selectedTask_clearsSelection() async {
        let fixture = await StoreFixture()
        let b = await fixture.add("B")
        let model = fixture.makeModel()
        model.hide(b)
        model.restore(b)
        model.select(b)
        model.undo()
        XCTAssertNil(model.selection)
    }

    func test_pendingDelete_cancelledByBackAndNewTask() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("P")
        await fixture.add("C", under: parent)
        let model = fixture.makeModel()
        model.hide(parent)
        model.showHidden()
        model.requestDelete(parent)
        XCTAssertNotNil(model.pendingDelete)
        model.showList()
        XCTAssertNil(model.pendingDelete)
        model.showHidden()
        model.requestDelete(parent)
        _ = model.handle(.newTask, textFieldFocused: false)
        XCTAssertNil(model.pendingDelete)
        XCTAssertNotNil(fixture.store.tree.task(parent))
    }

    func test_hiddenArea_escapeCancelsPendingDeleteFirst_returnConfirms() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("P")
        await fixture.add("C", under: parent)
        let model = fixture.makeModel()
        model.hide(parent)
        model.showHidden()
        model.requestDelete(parent)
        XCTAssertTrue(model.handle(.escape, textFieldFocused: false))
        XCTAssertNil(model.pendingDelete)
        XCTAssertTrue(model.isShowingHidden)
        model.requestDelete(parent)
        XCTAssertTrue(model.handle(.returnKey, textFieldFocused: false))
        XCTAssertNil(fixture.store.tree.task(parent))
        XCTAssertTrue(model.handle(.undo, textFieldFocused: false))
        XCTAssertEqual(model.hiddenRows.map(\.id), [parent])
    }

    func test_undo_cancelsPendingDelete() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("P")
        await fixture.add("C", under: parent)
        let model = fixture.makeModel()
        model.requestDelete(parent)
        model.undo()
        XCTAssertNil(model.pendingDelete)
    }

    func test_hide_underCollapsedParent_selectsNearestVisibleAncestor() async {
        let fixture = await StoreFixture()
        await fixture.add("First")
        let parent = await fixture.add("P")
        let child = await fixture.add("C", under: parent)
        let model = fixture.makeModel()
        model.select(child)
        model.hide(child)
        XCTAssertEqual(model.selection, parent)
    }

    func test_hide_draftUnderHiddenBranch_keepsTypedTask() async {
        let fixture = await StoreFixture()
        let parent = await fixture.add("P")
        let model = fixture.makeModel()
        model.beginSubtaskDraft(under: parent)
        model.updateDraft("Typed")
        model.hide(parent)
        XCTAssertNil(model.draft)
        XCTAssertEqual(fixture.store.tree.children(of: parent).map(\.title), ["Typed"])
    }

    func test_showHidden_navigationKeysIgnored() async {
        let fixture = await StoreFixture()
        let a = await fixture.add("A")
        await fixture.add("B")
        let model = fixture.makeModel()
        model.select(a)
        model.showHidden()
        for command: TaskListModel.KeyCommand in [.up, .down, .left, .right, .moveUp, .moveDown, .shiftTab] {
            XCTAssertFalse(model.handle(command, textFieldFocused: false), "\(command)")
        }
        XCTAssertEqual(model.selection, a)
        XCTAssertEqual(model.rows.map(\.task.title), ["A", "B"])
    }
}
