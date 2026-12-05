import Foundation

extension TaskTree {
    /// Sets or clears this task's due date. Subtasks never inherit it.
    public mutating func setDue(_ id: UUID, _ due: DueDate?, now: Date, calendar: Calendar = .current) throws {
        guard task(id) != nil else { throw TaskTreeError.notFound(id) }
        if let due, !due.isValid(calendar: calendar) { throw TaskTreeError.invalidDueDate }
        try update(id, now: now) { $0.due = due }
    }

    /// Exists, not completed and not effectively hidden. Only active tasks count and remind.
    public func isActive(_ id: UUID) -> Bool {
        guard let task = task(id) else { return false }
        return !task.isCompleted && !isEffectivelyHidden(id)
    }

    /// Nil when the task has no date (or doesn't exist).
    public func dueStatus(of id: UUID, now: Date, calendar: Calendar) -> DueStatus? {
        task(id)?.due?.status(now: now, calendar: calendar)
    }
}
