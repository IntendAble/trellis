import Foundation
import TrellisDomain

/// A task listed outside the outline (pinned section, hidden area), with its ancestors' titles.
struct BreadcrumbRow: Identifiable, Equatable {
    let task: TaskItem
    /// Ancestor titles, root first.
    let breadcrumb: [String]

    var id: UUID { task.id }
}

/// Pinning and hiding (BC-PIN-1, BC-HIDE-1/2).
extension TaskListModel {
    /// Pinned tasks that are not effectively hidden, oldest pin first.
    var pinnedRows: [BreadcrumbRow] {
        let tree = store.tree
        // Like the list: Hide mode applies only while Show is "All tasks" (BC-FILTER-3 overrides it). The list's
        // context exception (a completed parent with open subtasks) doesn't apply: pinned rows are flat.
        let leavesOutCompleted = completedDisplay == .hide && !revealCompleted && activeFilters.completion == .any
        return tree.pinnedTasks()
            .filter { task in
                // Same rule as the list: a completed task leaves once its whole top-level task is done.
                let root = tree.ancestors(of: task.id).first ?? task
                return !(leavesOutCompleted && task.isCompleted && root.isCompleted
                         && !lingering.contains(task.id) && !lingering.contains(root.id))
            }
            .map { BreadcrumbRow(task: $0, breadcrumb: tree.breadcrumb(for: $0.id)) }
    }

    /// Tasks hidden by themselves, most recently hidden first.
    var hiddenRows: [BreadcrumbRow] {
        let tree = store.tree
        return tree.hiddenRoots().map { BreadcrumbRow(task: $0, breadcrumb: tree.breadcrumb(for: $0.id)) }
    }

    var hiddenCount: Int {
        store.tree.hiddenRoots().count
    }

    func setPinned(_ id: UUID, _ pinned: Bool) {
        guard let task = store.tree.task(id), task.isPinned != pinned else { return }
        store.mutateTasks { tree, now in try tree.setPinned(id, pinned, now: now) }
    }

    /// Hides the task and its branch. Typed text is kept and the selection moves to a row that stays visible.
    func hide(_ id: UUID) {
        guard let task = store.tree.task(id), !task.isHidden else { return }
        commitOpenEditors()
        cancelDelete()
        if let editing = dueEditorID, editing == id || store.tree.ancestors(of: editing).contains(where: { $0.id == id }) {
            dueEditorID = nil
        }
        moveSelectionOffBranch(of: id)
        store.mutateTasks { tree, now in try tree.setHidden(id, true, now: now) }
    }

    /// Clears only this task's own hidden flag; a subtask hidden on its own stays hidden.
    func restore(_ id: UUID) {
        guard let task = store.tree.task(id), task.isHidden else { return }
        store.mutateTasks { tree, now in try tree.setHidden(id, false, now: now) }
    }

    /// Shows the Hidden tasks area in place of the list. Typed text is kept.
    func showHidden() {
        clearSearch()
        commitOpenEditors()
        dueEditorID = nil
        isShowingHidden = true
    }

    /// Leaves the Hidden tasks area; a delete confirmation started there is dropped with it.
    func showList() {
        clearSearch()
        cancelDelete()
        isShowingHidden = false
    }
}
