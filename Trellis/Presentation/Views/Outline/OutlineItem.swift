import Foundation
import TrellisDomain

/// One row of the outline table: a task, or one of the rows that open between tasks.
enum OutlineItem: Equatable {
    /// An ordinary task row (AppKit cell).
    case task(TaskCellModel)
    /// The task whose title is being typed (SwiftUI `TaskRowView` in a hosting view).
    case editing(id: UUID, rowIndex: Int)
    /// A new task being typed.
    case draft(id: UUID, depth: Int)
    /// `#tag` suggestions under the draft or the title being edited.
    case tags(depth: Int)
    /// Notes editor and details bar under a task.
    case notes(id: UUID, depth: Int)

    /// Stable identity: an item with the same key keeps its row (and its hosting view) across updates.
    var key: String {
        switch self {
        case .task(let model): "task-\(model.row.id)"
        case .editing(let id, _): "edit-\(id)"
        case .draft(let id, _): "draft-\(id)"
        case .tags: "tags"
        case .notes(let id, _): "notes-\(id)"
        }
    }

    /// Index in `TaskListModel.rows`, for task rows.
    var rowIndex: Int? {
        switch self {
        case .task(let model): model.rowIndex
        case .editing(_, let rowIndex): rowIndex
        default: nil
        }
    }

    var isHosted: Bool {
        if case .task = self { return false }
        return true
    }
}

/// Everything the table draws, read from the model in `TaskListView.body` so SwiftUI updates the table when
/// any of it changes.
struct OutlineSnapshot {
    var items: [OutlineItem] = []
    var rows: [VisibleRow] = []
    var selection: UUID?
    var scrollRequest = 0
    var dueEditorID: UUID?
    var theme = Theme()
    var style: CategoryIndicatorStyle = .trailingDot

    @MainActor
    static func make(model: TaskListModel, theme: Theme, style: CategoryIndicatorStyle) -> OutlineSnapshot {
        let rows = model.rows
        let draftIndex = model.draftRowIndex
        let hasTags = !model.tagSuggestions.isEmpty
        var items: [OutlineItem] = []
        items.reserveCapacity(rows.count + 3)
        func appendDraft() {
            guard let draft = model.draft else { return }
            let depth = draft.parentID.map { model.store.tree.depth(of: $0) + 1 } ?? 1
            items.append(.draft(id: draft.id, depth: depth))
            if hasTags { items.append(.tags(depth: depth)) }
        }
        for (index, row) in rows.enumerated() {
            if draftIndex == index { appendDraft() }
            if model.editingTitleID == row.id {
                items.append(.editing(id: row.id, rowIndex: index))
                if hasTags { items.append(.tags(depth: row.depth)) }
            } else {
                items.append(.task(TaskCellModel(
                    row: row,
                    rowIndex: index,
                    category: model.category(for: row.task),
                    due: model.dueDisplay(for: row.task),
                    isSelected: model.selection == row.id,
                    isNotesOpen: model.notesEditorID == row.id,
                    isDueEditorOpen: model.dueEditorID == row.id
                )))
            }
            if model.notesEditorID == row.id { items.append(.notes(id: row.id, depth: row.depth)) }
        }
        if draftIndex == rows.count { appendDraft() }
        return OutlineSnapshot(items: items, rows: rows, selection: model.selection, scrollRequest: model.scrollRequest,
                               dueEditorID: model.dueEditorID, theme: theme, style: style)
    }
}

/// How the table gets from one list of rows to the next with insert and remove animations.
enum OutlineDiff {
    struct Changes: Equatable {
        /// Indexes in the old list.
        let removed: IndexSet
        /// Indexes in the new list.
        let inserted: IndexSet
    }

    /// Rows to remove and insert, or nil when rows that stay changed order (a move or a re-sort: reload instead).
    static func changes(from old: [String], to new: [String]) -> Changes? {
        let oldSet = Set(old)
        let newSet = Set(new)
        guard oldSet.count == old.count, newSet.count == new.count else { return nil }
        let keptOld = old.filter(newSet.contains)
        let keptNew = new.filter(oldSet.contains)
        guard keptOld == keptNew else { return nil }
        return Changes(
            removed: IndexSet(old.indices.filter { !newSet.contains(old[$0]) }),
            inserted: IndexSet(new.indices.filter { !oldSet.contains(new[$0]) })
        )
    }
}
