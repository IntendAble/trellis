import Foundation

/// Reasons a task or category change is rejected. A rejected change leaves state untouched.
public enum TaskTreeError: Error, Equatable, Sendable {
    case notFound(UUID)
    case emptyTitle
    case maxDepthExceeded
    case cycle
    case noPreviousSibling
    case alreadyRoot
    case invalidIndex
    case duplicateCategoryName
    case categoryNotFound(UUID)
    case invalidDueDate
}
