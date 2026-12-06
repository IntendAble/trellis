import Foundation

extension TaskTree {
    public mutating func setPriority(_ id: UUID, _ priority: TaskPriority, now: Date) throws {
        try update(id, now: now) { $0.priority = priority }
    }

    /// Assigns a category (or none) to the task and every subtask under it, hidden and completed included.
    /// Tasks that already have it are left untouched.
    public mutating func setCategory(_ id: UUID, _ categoryID: UUID?, now: Date) throws {
        guard let task = task(id) else { throw TaskTreeError.notFound(id) }
        for item in [task] + descendants(of: id) where item.categoryID != categoryID {
            try update(item.id, now: now) { $0.categoryID = categoryID }
        }
    }

    /// True when the task or a subtask under it has a category other than `categoryID`.
    public func categoryDiffers(in id: UUID, from categoryID: UUID?) -> Bool {
        guard let task = task(id) else { return false }
        return ([task] + descendants(of: id)).contains { $0.categoryID != categoryID }
    }

    /// Unassigns `categoryID` from every task (hidden and completed included). Returns the affected ids.
    @discardableResult
    public mutating func clearCategory(_ categoryID: UUID, now: Date) -> [UUID] {
        let affected = tasksByID.values.filter { $0.categoryID == categoryID }.map(\.id)
        for id in affected {
            try? update(id, now: now) { $0.categoryID = nil }
        }
        return affected
    }

    /// Pinning an already pinned task keeps its original `pinnedAt`.
    public mutating func setPinned(_ id: UUID, _ pinned: Bool, now: Date) throws {
        guard let task = task(id) else { throw TaskTreeError.notFound(id) }
        guard pinned != task.isPinned else { return }
        try update(id, now: now) { $0.pinnedAt = pinned ? now : nil }
    }

    /// Hiding an already hidden task keeps its original `hiddenAt`.
    public mutating func setHidden(_ id: UUID, _ hidden: Bool, now: Date) throws {
        guard let task = task(id) else { throw TaskTreeError.notFound(id) }
        guard hidden != task.isHidden else { return }
        try update(id, now: now) { $0.hiddenAt = hidden ? now : nil }
    }

    /// True when the task or any ancestor is hidden.
    public func isEffectivelyHidden(_ id: UUID) -> Bool {
        guard let task = task(id) else { return false }
        return task.isHidden || ancestors(of: id).contains(where: \.isHidden)
    }

    /// Pinned tasks that are not effectively hidden, oldest pin first.
    public func pinnedTasks() -> [TaskItem] {
        tasksByID.values
            .filter { $0.isPinned && !isEffectivelyHidden($0.id) }
            .sorted { ($0.pinnedAt!, $0.createdAt, $0.id.uuidString) < ($1.pinnedAt!, $1.createdAt, $1.id.uuidString) }
    }

    /// Tasks hidden by themselves (not via an ancestor), most recently hidden first.
    public func hiddenRoots() -> [TaskItem] {
        tasksByID.values
            .filter(\.isHidden)
            .sorted { ($0.hiddenAt!, $0.id.uuidString) > ($1.hiddenAt!, $1.id.uuidString) }
    }

    /// Ancestor titles, root first.
    public func breadcrumb(for id: UUID) -> [String] {
        ancestors(of: id).map(\.title)
    }
}
