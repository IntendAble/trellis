import CoreGraphics
import TrellisDomain

/// The short line from a guide into one direct child. Green once that child is completed.
struct LatticeBranch: Equatable {
    let row: Int
    let isComplete: Bool
}

/// One hierarchy guide: from an expanded parent's row down to its last visible descendant.
struct LatticeSegment: Equatable {
    let parentRow: Int
    let lastRow: Int
    let depth: Int
    /// Share of the guide filled with the growth color (the parent's progress).
    let fraction: Double
    /// Context rows draw the guide without growth (UI_DESIGN_SYSTEM §3).
    let isContext: Bool
    /// One per visible direct child, in order.
    let branches: [LatticeBranch]
}

enum LatticeLayout {
    static func segments(for rows: [VisibleRow]) -> [LatticeSegment] {
        rows.indices.compactMap { index in
            let row = rows[index]
            guard row.isExpanded, index + 1 < rows.count, rows[index + 1].depth > row.depth else { return nil }
            var last = index + 1
            while last + 1 < rows.count, rows[last + 1].depth > row.depth { last += 1 }
            let branches = (index + 1...last)
                .filter { rows[$0].depth == row.depth + 1 }
                .map { LatticeBranch(row: $0, isComplete: rows[$0].task.isCompleted) }
            return LatticeSegment(
                parentRow: index,
                lastRow: last,
                depth: row.depth,
                fraction: row.progress?.fraction ?? 0,
                isContext: row.isContextOnly,
                branches: branches
            )
        }
    }
}

/// Pointer → gap math for drag and drop. Works with only the rows the lazy list has realized.
enum DropGeometry {
    /// The gap (0...rowCount) under `y`, judged against the nearest realized row.
    static func gap(forY y: CGFloat, frames: [Int: CGRect], rowCount: Int) -> Int {
        guard let nearest = frames.min(by: { distance(y, $0.value) < distance(y, $1.value) }) else { return 0 }
        let gap = y < nearest.value.midY ? nearest.key : nearest.key + 1
        return min(max(gap, 0), rowCount)
    }

    /// y of the insertion line for `gap`.
    static func indicatorY(gap: Int, frames: [Int: CGRect]) -> CGFloat {
        if let above = frames[gap - 1] { return above.maxY }
        if let below = frames[gap] { return below.minY }
        return 0
    }

    private static func distance(_ y: CGFloat, _ frame: CGRect) -> CGFloat {
        if y < frame.minY { return frame.minY - y }
        if y > frame.maxY { return y - frame.maxY }
        return 0
    }
}
