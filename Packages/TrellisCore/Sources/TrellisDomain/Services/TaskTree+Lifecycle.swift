import Foundation

/// Everything needed to put a deleted branch back exactly as it was.
public struct DeletedSubtree: Sendable, Equatable {
    public let rootID: UUID
    public let originalParentID: UUID?
    public let originalIndex: Int
    /// The root followed by its descendants, unmodified.
    public let tasks: [TaskItem]
}

extension TaskTree {
    /// Number of descendants at all levels (for the delete confirmation).
    public func descendantCount(of id: UUID) -> Int {
        descendants(of: id).count
    }

    /// Removes `id` and all its descendants; former siblings are renumbered.
    @discardableResult
    public mutating func deleteSubtree(_ id: UUID) throws -> DeletedSubtree {
        guard let root = task(id) else { throw TaskTreeError.notFound(id) }
        let removed = [root] + descendants(of: id)
        let removedIDs = Set(removed.map(\.id))
        let siblings = (childIDs[root.parentID] ?? []).filter { $0 != id }

        var remaining = tasksByID
        for removedID in removedIDs { remaining[removedID] = nil }
        replaceAll(remaining)
        setChildOrder(siblings, of: root.parentID)

        return DeletedSubtree(
            rootID: id,
            originalParentID: root.parentID,
            originalIndex: root.sortIndex,
            tasks: removed
        )
    }

    /// Re-inserts a deleted branch with its original ids and fields.
    ///
    /// Goes back under the original parent at `min(originalIndex, siblingCount)`; becomes a root when the
    /// parent is gone or the branch no longer fits within depth 4. Throws `.invalidIndex` if any id already exists.
    public mutating func restore(_ deleted: DeletedSubtree) throws {
        guard deleted.tasks.allSatisfy({ task($0.id) == nil }),
              var root = deleted.tasks.first(where: { $0.id == deleted.rootID }) else {
            throw TaskTreeError.invalidIndex
        }

        var parentID = deleted.originalParentID
        if let candidate = parentID {
            let fits = task(candidate) != nil
                && depth(of: candidate) + Self.height(of: deleted) <= Self.maxDepth
            if !fits { parentID = nil }
        }
        root.parentID = parentID

        var siblings = childIDs[parentID] ?? []
        siblings.insert(root.id, at: min(deleted.originalIndex, siblings.count))

        var merged = tasksByID
        for item in deleted.tasks { merged[item.id] = item }
        merged[root.id] = root
        replaceAll(merged)
        setChildOrder(siblings, of: parentID)
    }

    /// Sets completion for one task only; children and parents are never touched.
    public mutating func setCompleted(_ id: UUID, _ completed: Bool, now: Date) throws {
        try update(id, now: now) {
            $0.isCompleted = completed
            $0.completedAt = completed ? now : nil
        }
    }

    /// Completed descendants over all descendants (every level, hidden included); nil without descendants.
    public func progress(of id: UUID) -> TaskProgress? {
        let all = descendants(of: id)
        guard !all.isEmpty else { return nil }
        return TaskProgress(completed: all.count(where: \.isCompleted), total: all.count)
    }

    private static func height(of deleted: DeletedSubtree) -> Int {
        let byParent = Dictionary(grouping: deleted.tasks, by: \.parentID)
        func height(_ id: UUID) -> Int {
            1 + (byParent[id] ?? []).map { height($0.id) }.max(default: 0)
        }
        return height(deleted.rootID)
    }
}
