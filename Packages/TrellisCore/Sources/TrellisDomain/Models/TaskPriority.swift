/// Task importance. Raw values are persisted; do not reorder.
public enum TaskPriority: Int, CaseIterable, Comparable, Sendable {
    case none = 0
    case low
    case medium
    case high
    case urgent

    public static func < (lhs: TaskPriority, rhs: TaskPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}
