import Foundation

/// Where a dragged task lands, in `move(_:toParent:at:now:)` terms.
public struct DropTarget: Equatable, Sendable {
    public let parentID: UUID?
    public let index: Int

    public init(parentID: UUID?, index: Int) {
        self.parentID = parentID
        self.index = index
    }
}

extension TaskTree {
    /// Resolves a drop between visible rows into a parent and sibling index, or nil when the drop isn't allowed.
    ///
    /// - Parameters:
    ///   - rows: the rows currently shown, including the dragged task.
    ///   - insertionIndex: the gap in `rows` under the pointer, `0...rows.count`.
    ///   - proposedDepth: the depth the pointer's horizontal position suggests; clamped to what the gap allows.
    public func dropTarget(moving id: UUID, rows: [VisibleRow], insertionIndex: Int, proposedDepth: Int) -> DropTarget? {
        guard task(id) != nil else { return nil }

        // The dragged branch can't be a drop neighbor of itself.
        let branch = Set([id] + descendants(of: id).map(\.id))
        let removedBeforeGap = rows.prefix(max(0, min(insertionIndex, rows.count))).count { branch.contains($0.id) }
        let remaining = rows.filter { !branch.contains($0.id) }
        let gap = max(0, min(insertionIndex - removedBeforeGap, remaining.count))

        let previous = gap > 0 ? remaining[gap - 1] : nil
        let next = gap < remaining.count ? remaining[gap] : nil

        let minDepth = max(1, next?.depth ?? 1)
        var maxDepth = (previous?.depth ?? 0) + 1
        if let previous, previous.hasChildren, !previous.isExpanded {
            maxDepth = previous.depth           // never drop inside a collapsed branch
        }
        guard minDepth <= maxDepth else { return nil }
        let depth = min(max(proposedDepth, minDepth), maxDepth)

        let target: DropTarget
        if let previous {
            if depth == previous.depth + 1 {
                target = DropTarget(parentID: previous.id, index: 0)
            } else {
                let chain = ancestors(of: previous.id).map(\.id) + [previous.id]
                let sibling = chain[depth - 1]
                let parentID = task(sibling)?.parentID
                let siblings = children(of: parentID).map(\.id).filter { $0 != id }
                guard let position = siblings.firstIndex(of: sibling) else { return nil }
                target = DropTarget(parentID: parentID, index: position + 1)
            }
        } else {
            target = DropTarget(parentID: nil, index: 0)
        }

        guard canMove(id, toParent: target.parentID) else { return nil }
        return target
    }
}
