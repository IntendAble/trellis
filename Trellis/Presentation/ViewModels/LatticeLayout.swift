import TrellisDomain

/// One hierarchy guide: from an expanded parent's row down to its last visible descendant.
struct LatticeSegment: Equatable {
    let parentRow: Int
    let lastRow: Int
    let depth: Int
    /// Share of the guide filled with the growth color (the parent's progress).
    let fraction: Double
    /// Context rows draw the guide without growth (UI_DESIGN_SYSTEM §3).
    let isContext: Bool
}

enum LatticeLayout {
    static func segments(for rows: [VisibleRow]) -> [LatticeSegment] {
        rows.indices.compactMap { index in
            let row = rows[index]
            guard row.isExpanded, index + 1 < rows.count, rows[index + 1].depth > row.depth else { return nil }
            var last = index + 1
            while last + 1 < rows.count, rows[last + 1].depth > row.depth { last += 1 }
            return LatticeSegment(
                parentRow: index,
                lastRow: last,
                depth: row.depth,
                fraction: row.progress?.fraction ?? 0,
                isContext: row.isContextOnly
            )
        }
    }
}
