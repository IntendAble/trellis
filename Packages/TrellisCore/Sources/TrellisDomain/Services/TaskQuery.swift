import Foundation

public enum CategoryFilter: Hashable, Sendable {
    case all
    case uncategorized
    case category(UUID)
}

public enum CompletionFilter: String, CaseIterable, Sendable {
    case any, open, completed
}

/// The "Completed tasks" setting.
public enum CompletedDisplay: String, CaseIterable, Sendable {
    case showInPlace, hide
}

public enum TaskSort: String, CaseIterable, Sendable {
    case custom, priority, created, updated, alphabetical
    /// Dated tasks first, soonest first (a date-only task at the start of its day); undated after, in custom order.
    case dueDate
}

/// Everything that decides which rows the main list shows.
public struct TaskQuery: Equatable, Sendable {
    public var category: CategoryFilter = .all
    public var minimumPriority: TaskPriority? = nil
    public var completion: CompletionFilter = .any
    public var completedDisplay: CompletedDisplay = .showInPlace
    /// Temporary reveal from the footer's "N completed" while in hide mode.
    public var revealCompleted: Bool = false
    public var sort: TaskSort = .custom
    /// "Due" filter: open tasks due today or overdue.
    public var dueOnly: Bool = false
    /// Clock and calendar for the Due filter and the due date sort.
    public var now: Date = .distantPast
    public var calendar: Calendar = Calendar(identifier: .gregorian)
    public var expanded: Set<UUID> = []
    /// Just-created tasks that stay visible until the view changes.
    public var alwaysVisible: Set<UUID> = []
    /// Just-completed tasks Hide mode keeps on screen for a moment, so the change is seen before the row leaves.
    public var lingering: Set<UUID> = []

    public init() {}

    public var isFiltering: Bool {
        category != .all || minimumPriority != nil || completion != .any || dueOnly
    }

    /// Indent, outdent and drag are allowed only in custom order without filters.
    public var allowsStructuralEdits: Bool {
        sort == .custom && !isFiltering
    }
}

/// One row of the main list.
public struct VisibleRow: Identifiable, Equatable, Sendable {
    public let task: TaskItem
    public let depth: Int
    public let hasChildren: Bool
    public let isExpanded: Bool
    /// Shown only because a descendant matches; drawn dimmed and not selectable.
    public let isContextOnly: Bool
    public let progress: TaskProgress?

    public var id: UUID { task.id }
}

public struct SearchResult: Identifiable, Equatable, Sendable {
    public let task: TaskItem
    /// Ancestor titles, root first.
    public let breadcrumb: [String]

    public var id: UUID { task.id }
}
