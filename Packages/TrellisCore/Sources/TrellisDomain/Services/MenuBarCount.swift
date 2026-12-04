import Foundation

/// What the number next to the menu bar icon counts.
public enum MenuBarCountMode: String, CaseIterable, Sendable {
    case dueToday, open, off
}

public enum MenuBarCount {
    /// Nil when the count is turned off. Zero means "show no number".
    public static func value(tree: TaskTree, mode: MenuBarCountMode, now: Date, calendar: Calendar) -> Int? {
        let active = { (task: TaskItem) in tree.isActive(task.id) }
        switch mode {
        case .off:
            return nil
        case .open:
            return tree.tasksByID.values.filter(active).count
        case .dueToday:
            return tree.tasksByID.values.filter { task in
                guard active(task), let status = task.due?.status(now: now, calendar: calendar) else { return false }
                return status != .upcoming
            }.count
        }
    }
}
