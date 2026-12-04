import Foundation

/// A single task. Hierarchy is expressed through `parentID`; all rules about it live in `TaskTree`.
public struct TaskItem: Identifiable, Sendable, Equatable, Hashable {
    public let id: UUID
    public var parentID: UUID?
    public var title: String
    public var notes: String
    public var isCompleted: Bool
    public var completedAt: Date?
    public var priority: TaskPriority
    public var categoryID: UUID?
    /// Position among siblings, contiguous from 0.
    public var sortIndex: Int
    /// Non-nil when pinned; also orders the pinned section.
    public var pinnedAt: Date?
    /// Non-nil when this task itself is hidden (not via an ancestor).
    public var hiddenAt: Date?
    /// Optional due date; never inherited by subtasks.
    public var due: DueDate?
    public let createdAt: Date
    public var updatedAt: Date

    public init(
        id: UUID = UUID(),
        parentID: UUID? = nil,
        title: String,
        notes: String = "",
        isCompleted: Bool = false,
        completedAt: Date? = nil,
        priority: TaskPriority = .none,
        categoryID: UUID? = nil,
        sortIndex: Int = 0,
        pinnedAt: Date? = nil,
        hiddenAt: Date? = nil,
        due: DueDate? = nil,
        createdAt: Date,
        updatedAt: Date
    ) {
        self.id = id
        self.parentID = parentID
        self.title = title
        self.notes = notes
        self.isCompleted = isCompleted
        self.completedAt = completedAt
        self.priority = priority
        self.categoryID = categoryID
        self.sortIndex = sortIndex
        self.pinnedAt = pinnedAt
        self.hiddenAt = hiddenAt
        self.due = due
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    public var isPinned: Bool { pinnedAt != nil }
    public var isHidden: Bool { hiddenAt != nil }
}
