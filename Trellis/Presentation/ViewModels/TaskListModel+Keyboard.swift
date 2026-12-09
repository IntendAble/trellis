import Foundation
import TrellisDomain

extension TaskListModel {
    enum KeyCommand: Equatable {
        case up, down, left, right, space, tab, shiftTab, returnKey, delete, escape, moveUp, moveDown
        case newTask, newSubtask, undo, redo, toggleNotes, editDue
        /// ⌥1…⌥9: the nth category in Settings order; ⌥0: no category (BC-CAT-3).
        case setCategory(Int)
    }

    /// Routes a key press. Returns false when the key should fall through (to a text field, or to close the popover).
    ///
    /// Row commands are ignored while a text field has focus so typing is never hijacked (spec §9).
    func handle(_ command: KeyCommand, textFieldFocused: Bool) -> Bool {
        if isShowingHidden { return handleInHiddenArea(command) }
        if isSearching { return handleWhileSearching(command) }
        switch command {
        case .escape:
            return cancelInnermost()
        case .newTask:
            beginRootDraft()
            return true
        case .newSubtask:
            guard let selection else { return false }
            beginSubtaskDraft(under: selection)
            return true
        case .toggleNotes:
            // ⌘I works while typing notes too, so the same key closes what it opened.
            guard let id = notesEditorID ?? selection else { return false }
            toggleNotesEditor(id)
            return true
        case .returnKey where pendingDelete != nil:
            confirmDelete()
            return true
        default:
            break
        }

        guard !textFieldFocused else { return false }

        switch command {
        case .moveUp:
            // Only a row on screen: the selection can sit inside a collapsed branch.
            guard let selection = selectedRow?.id else { return false }
            moveAmongSiblings(selection, by: -1)
        case .moveDown:
            // Only a row on screen: the selection can sit inside a collapsed branch.
            guard let selection = selectedRow?.id else { return false }
            moveAmongSiblings(selection, by: 1)
        case .up:
            moveSelection(by: -1)
        case .down:
            moveSelection(by: 1)
        case .editDue:
            guard let row = selectedRow, !row.isContextOnly else { return false }
            openDueEditor(row.id)
        case .undo:
            undo()
        case .redo:
            redo()
        case .left:
            guard let row = selectedRow else { return false }
            if row.hasChildren, row.isExpanded {
                setExpanded(row.id, false)
            } else if let parentID = row.task.parentID, !isContextOnly(parentID) {
                select(parentID)
            }
        case .right:
            guard let row = selectedRow, row.hasChildren else { return false }
            setExpanded(row.id, true)
        case .space:
            guard let row = selectedRow, !row.isContextOnly else { return false }
            toggleCompleted(row.id)
        case .tab:
            // Only a row on screen: the selection can sit inside a collapsed branch.
            guard let selection = selectedRow?.id else { return false }
            indent(selection)
        case .shiftTab:
            // Only a row on screen: the selection can sit inside a collapsed branch.
            guard let selection = selectedRow?.id else { return false }
            outdent(selection)
        case .returnKey:
            // Only a row on screen: the selection can sit inside a collapsed branch.
            guard let selection = selectedRow?.id else { return false }
            beginEditingTitle(selection)
        case .delete:
            // Only a row on screen: the selection can sit inside a collapsed branch.
            guard let selection = selectedRow?.id else { return false }
            requestDelete(selection)
        case .setCategory(let number):
            guard let row = selectedRow, !row.isContextOnly else { return false }
            let categoryID: UUID?
            if number == 0 {
                categoryID = nil
            } else {
                guard (1...categories.count).contains(number) else { return false }
                categoryID = categories[number - 1].id
            }
            setCategory(row.id, categoryID)
        case .escape, .newTask, .newSubtask, .toggleNotes:
            return false
        }
        return true
    }

    /// Search results replace the list, so row keys would act on rows that aren't on screen.
    private func handleWhileSearching(_ command: KeyCommand) -> Bool {
        switch command {
        case .escape:
            if pendingDelete != nil { cancelDelete() } else { clearSearch() }
        case .returnKey where pendingDelete != nil:
            confirmDelete()
        case .newTask:
            clearSearch()
            beginRootDraft()
        case .undo:
            undo()
        case .redo:
            redo()
        default:
            return false
        }
        return true
    }

    /// The Hidden tasks area has no selection: row keys would act on rows that aren't on screen.
    private func handleInHiddenArea(_ command: KeyCommand) -> Bool {
        switch command {
        case .escape:
            if pendingDelete != nil {
                cancelDelete()
            } else if isSearching {
                clearSearch()
            } else {
                showList()
            }
        case .returnKey where pendingDelete != nil:
            confirmDelete()
        case .newTask:
            beginRootDraft()
        case .undo:
            undo()
        case .redo:
            redo()
        default:
            return false
        }
        return true
    }

    private var selectedRow: VisibleRow? {
        guard let selection else { return nil }
        return rows.first { $0.id == selection }
    }

    /// Escape closes the innermost thing in progress; with nothing open it lets the popover close (ML-4).
    private func cancelInnermost() -> Bool {
        if pendingDelete != nil {
            cancelDelete()
        } else if editingTitleID != nil {
            cancelEditingTitle()
        } else if draft != nil {
            finishDraft()
        } else if notesEditorID != nil, let id = notesEditorID {
            toggleNotesEditor(id)
        } else {
            return false
        }
        return true
    }
}
