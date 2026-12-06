import Foundation

/// Storage for tasks. Each `apply` is a single transaction.
public protocol TaskRepository: Sendable {
    func fetchTasks() async throws -> [TaskItem]
    func apply(_ changes: TaskChangeSet) async throws
}

/// Storage for categories.
public protocol CategoryRepository: Sendable {
    func fetchCategories() async throws -> [Category]
    func apply(_ changes: CategoryChangeSet) async throws
    /// Deletes a category and writes the given task updates in one transaction.
    func deleteCategory(_ id: UUID, updatingTasks: [TaskItem]) async throws
    /// Writes category and task changes in one transaction (categories first): an import or an undo that touches both.
    /// It lives here, on the category side, because one store implements both protocols (`SwiftDataStore`); a split
    /// store would need a joint transaction.
    func apply(categories: CategoryChangeSet, tasks: TaskChangeSet) async throws
}
