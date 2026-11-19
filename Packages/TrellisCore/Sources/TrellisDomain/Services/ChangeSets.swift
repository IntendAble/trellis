import Foundation

/// Task records to write and delete so storage matches a new tree. Applied as one transaction.
public struct TaskChangeSet: Equatable, Sendable {
    public var upserts: [TaskItem]
    public var deletions: Set<UUID>

    public init(upserts: [TaskItem] = [], deletions: Set<UUID> = []) {
        self.upserts = upserts
        self.deletions = deletions
    }

    public var isEmpty: Bool { upserts.isEmpty && deletions.isEmpty }

    public static func between(_ old: TaskTree, _ new: TaskTree) -> TaskChangeSet {
        let upserts = new.tasksByID.values
            .filter { old.tasksByID[$0.id] != $0 }
            .sorted { $0.id.uuidString < $1.id.uuidString }
        let deletions = Set(old.tasksByID.keys).subtracting(new.tasksByID.keys)
        return TaskChangeSet(upserts: upserts, deletions: deletions)
    }
}

/// Category records to write and delete so storage matches a new catalog.
public struct CategoryChangeSet: Equatable, Sendable {
    public var upserts: [Category]
    public var deletions: Set<UUID>

    public init(upserts: [Category] = [], deletions: Set<UUID> = []) {
        self.upserts = upserts
        self.deletions = deletions
    }

    public var isEmpty: Bool { upserts.isEmpty && deletions.isEmpty }

    public static func between(_ old: [Category], _ new: [Category]) -> CategoryChangeSet {
        let oldByID = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let upserts = new
            .filter { oldByID[$0.id] != $0 }
            .sorted { $0.id.uuidString < $1.id.uuidString }
        let deletions = Set(old.map(\.id)).subtracting(new.map(\.id))
        return CategoryChangeSet(upserts: upserts, deletions: deletions)
    }
}
