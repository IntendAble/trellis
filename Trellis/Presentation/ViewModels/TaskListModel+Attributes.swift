import Foundation
import TrellisDomain

/// Priority and category of tasks (BC-PRI-1, BC-CAT-3).
extension TaskListModel {
    /// Categories in the user's order.
    var categories: [TrellisDomain.Category] {
        store.catalog.ordered
    }

    /// The task's category, or nil when it has none or it no longer exists.
    func category(for task: TaskItem) -> TrellisDomain.Category? {
        task.categoryID.flatMap { store.catalog.category($0) }
    }

    func setPriority(_ id: UUID, _ priority: TaskPriority) {
        guard let task = store.tree.task(id), task.priority != priority, !isContextOnly(id) else { return }
        changeKeepingSelection { store.mutateTasks { tree, now in try tree.setPriority(id, priority, now: now) } }
    }

    /// Assigns a category to the task and every subtask under it, as one undo step.
    func setCategory(_ id: UUID, _ categoryID: UUID?) {
        guard store.tree.categoryDiffers(in: id, from: categoryID), !isContextOnly(id) else { return }
        changeKeepingSelection { store.mutateTasks { tree, now in try tree.setCategory(id, categoryID, now: now) } }
    }
}
