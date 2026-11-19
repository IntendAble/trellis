import Foundation

/// An indexed snapshot of all tasks and the single owner of the hierarchy rules.
///
/// Mutating methods either succeed completely or throw a `TaskTreeError` and leave the tree unchanged.
public struct TaskTree: Sendable, Equatable {
    public static let maxDepth = 4

    private(set) var tasksByID: [UUID: TaskItem]
    /// Child ids per parent (nil = roots), sorted by `sortIndex`.
    private(set) var childIDs: [UUID?: [UUID]]

    /// Builds a tree from trusted records. Use `TaskTree.repaired(_:validCategoryIDs:)` for untrusted input.
    public init(tasks: [TaskItem]) {
        tasksByID = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { _, latest in latest })
        childIDs = [:]
        reindex()
    }

    public static func == (lhs: TaskTree, rhs: TaskTree) -> Bool {
        lhs.tasksByID == rhs.tasksByID
    }

    // MARK: - Reading

    /// All tasks in depth-first tree order.
    public var allTasks: [TaskItem] {
        var result: [TaskItem] = []
        result.reserveCapacity(tasksByID.count)
        func visit(_ parent: UUID?) {
            for id in childIDs[parent] ?? [] {
                guard let task = tasksByID[id] else { continue }
                result.append(task)
                visit(id)
            }
        }
        visit(nil)
        return result
    }

    public func task(_ id: UUID) -> TaskItem? {
        tasksByID[id]
    }

    /// Children of `parentID` (nil = roots), ordered by `sortIndex`.
    public func children(of parentID: UUID?) -> [TaskItem] {
        (childIDs[parentID] ?? []).compactMap { tasksByID[$0] }
    }

    /// Root = 1. Returns 0 for an unknown id.
    public func depth(of id: UUID) -> Int {
        guard tasksByID[id] != nil else { return 0 }
        return ancestors(of: id).count + 1
    }

    /// A task without children = 1.
    public func subtreeHeight(of id: UUID) -> Int {
        1 + (childIDs[id] ?? []).map { subtreeHeight(of: $0) }.max(default: 0)
    }

    /// Ancestors ordered root first.
    public func ancestors(of id: UUID) -> [TaskItem] {
        var chain: [TaskItem] = []
        var visited: Set<UUID> = [id]
        var current = tasksByID[id]?.parentID
        while let parentID = current, let parent = tasksByID[parentID], visited.insert(parentID).inserted {
            chain.append(parent)
            current = parent.parentID
        }
        return chain.reversed()
    }

    /// Descendants in depth-first order.
    public func descendants(of id: UUID) -> [TaskItem] {
        var result: [TaskItem] = []
        func visit(_ parent: UUID) {
            for childID in childIDs[parent] ?? [] {
                guard let child = tasksByID[childID] else { continue }
                result.append(child)
                visit(childID)
            }
        }
        visit(id)
        return result
    }

    public func canAddChild(to id: UUID) -> Bool {
        tasksByID[id] != nil && depth(of: id) < Self.maxDepth
    }

    // MARK: - Creating and editing

    @discardableResult
    public mutating func create(
        title: String,
        parentID: UUID?,
        categoryID: UUID? = nil,
        id: UUID = UUID(),
        now: Date
    ) throws -> TaskItem {
        guard let normalized = TitleNormalizer.normalize(title) else { throw TaskTreeError.emptyTitle }
        if let parentID {
            guard tasksByID[parentID] != nil else { throw TaskTreeError.notFound(parentID) }
            guard canAddChild(to: parentID) else { throw TaskTreeError.maxDepthExceeded }
        }
        let task = TaskItem(
            id: id,
            parentID: parentID,
            title: normalized,
            categoryID: categoryID,
            sortIndex: childIDs[parentID]?.count ?? 0,
            createdAt: now,
            updatedAt: now
        )
        tasksByID[id] = task
        childIDs[parentID, default: []].append(id)
        return task
    }

    public mutating func rename(_ id: UUID, to title: String, now: Date) throws {
        guard let normalized = TitleNormalizer.normalize(title) else { throw TaskTreeError.emptyTitle }
        try update(id, now: now) { $0.title = normalized }
    }

    public mutating func setNotes(_ id: UUID, _ notes: String, now: Date) throws {
        try update(id, now: now) { $0.notes = notes }
    }

    // MARK: - Internals shared by extensions

    /// Applies `change` to one task and bumps its `updatedAt`.
    mutating func update(_ id: UUID, now: Date, _ change: (inout TaskItem) -> Void) throws {
        guard var task = tasksByID[id] else { throw TaskTreeError.notFound(id) }
        change(&task)
        task.updatedAt = now
        tasksByID[id] = task
    }

    /// Replaces records wholesale and rebuilds the index. Callers keep invariants.
    mutating func replaceAll(_ tasks: [UUID: TaskItem]) {
        tasksByID = tasks
        reindex()
    }

    /// Rewrites `sortIndex` of `parentID`'s children to match `orderedIDs`.
    mutating func setChildOrder(_ orderedIDs: [UUID], of parentID: UUID?) {
        for (index, id) in orderedIDs.enumerated() where tasksByID[id]?.sortIndex != index {
            tasksByID[id]?.sortIndex = index
        }
        childIDs[parentID] = orderedIDs.isEmpty ? nil : orderedIDs
    }

    private mutating func reindex() {
        var grouped: [UUID?: [TaskItem]] = [:]
        for task in tasksByID.values {
            grouped[task.parentID, default: []].append(task)
        }
        childIDs = grouped.mapValues { siblings in
            siblings
                .sorted { ($0.sortIndex, $0.createdAt, $0.id.uuidString) < ($1.sortIndex, $1.createdAt, $1.id.uuidString) }
                .map(\.id)
        }
    }
}

extension Sequence where Element == Int {
    func max(default value: Int) -> Int { self.max() ?? value }
}
