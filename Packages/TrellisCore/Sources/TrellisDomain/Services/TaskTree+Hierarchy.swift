import Foundation

extension TaskTree {
    /// Whether `id` (with its subtree) may move under `newParentID` without a cycle or exceeding depth 4.
    public func canMove(_ id: UUID, toParent newParentID: UUID?) -> Bool {
        validateMove(id, toParent: newParentID) == nil
    }

    public func canIndent(_ id: UUID) -> Bool {
        guard let target = previousSibling(of: id) else { return false }
        return canMove(id, toParent: target.id)
    }

    public func canOutdent(_ id: UUID) -> Bool {
        task(id)?.parentID != nil
    }

    /// Moves `id` and its subtree under `newParentID` at `index`.
    ///
    /// `index` is the position among the destination siblings after removing the task from its
    /// current place, in `0...count`.
    public mutating func move(_ id: UUID, toParent newParentID: UUID?, at index: Int, now: Date) throws {
        if let error = validateMove(id, toParent: newParentID) { throw error }
        guard let task = task(id) else { throw TaskTreeError.notFound(id) }

        var source = childIDs[task.parentID] ?? []
        source.removeAll { $0 == id }
        var destination = task.parentID == newParentID ? source : (childIDs[newParentID] ?? [])
        guard (0...destination.count).contains(index) else { throw TaskTreeError.invalidIndex }
        destination.insert(id, at: index)

        try update(id, now: now) { $0.parentID = newParentID }
        if task.parentID != newParentID {
            setChildOrder(source, of: task.parentID)
        }
        setChildOrder(destination, of: newParentID)
    }

    /// Makes `id` the last child of its previous sibling.
    public mutating func indent(_ id: UUID, now: Date) throws {
        guard task(id) != nil else { throw TaskTreeError.notFound(id) }
        guard let target = previousSibling(of: id) else { throw TaskTreeError.noPreviousSibling }
        let count = childIDs[target.id]?.count ?? 0
        try move(id, toParent: target.id, at: count, now: now)
    }

    /// Makes `id` the next sibling of its current parent.
    public mutating func outdent(_ id: UUID, now: Date) throws {
        guard let task = task(id) else { throw TaskTreeError.notFound(id) }
        guard let parentID = task.parentID, let parent = self.task(parentID) else { throw TaskTreeError.alreadyRoot }
        // The parent's position is unaffected by removing `id`, which lives one level below.
        try move(id, toParent: parent.parentID, at: parent.sortIndex + 1, now: now)
    }

    // MARK: - Private

    private func previousSibling(of id: UUID) -> TaskItem? {
        guard let task = task(id) else { return nil }
        let siblings = childIDs[task.parentID] ?? []
        guard let position = siblings.firstIndex(of: id), position > 0 else { return nil }
        return self.task(siblings[position - 1])
    }

    private func validateMove(_ id: UUID, toParent newParentID: UUID?) -> TaskTreeError? {
        guard task(id) != nil else { return .notFound(id) }
        guard let newParentID else {
            return subtreeHeight(of: id) > Self.maxDepth ? .maxDepthExceeded : nil
        }
        guard task(newParentID) != nil else { return .notFound(newParentID) }
        if newParentID == id || ancestors(of: newParentID).contains(where: { $0.id == id }) {
            return .cycle
        }
        if depth(of: newParentID) + subtreeHeight(of: id) > Self.maxDepth {
            return .maxDepthExceeded
        }
        return nil
    }
}
