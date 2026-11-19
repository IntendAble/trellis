/// Completed descendants out of all descendants of a task.
public struct TaskProgress: Sendable, Equatable, Hashable {
    public let completed: Int
    public let total: Int

    public init(completed: Int, total: Int) {
        self.completed = completed
        self.total = total
    }

    public var fraction: Double {
        total == 0 ? 0 : Double(completed) / Double(total)
    }
}
