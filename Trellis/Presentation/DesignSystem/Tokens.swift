import AppKit
import SwiftUI

/// Design tokens from docs/UI_DESIGN_SYSTEM.md §2. Use these instead of literals.
enum Tokens {
    static let space1: CGFloat = 4
    static let space2: CGFloat = 8
    static let space3: CGFloat = 12
    static let space4: CGFloat = 16
    /// Horizontal step per hierarchy level.
    static let indent: CGFloat = 14
    static let rowHeight: CGFloat = 28
    static let selectionRadius: CGFloat = 6
    static let fieldRadius: CGFloat = 5
    static let popoverWidth: CGFloat = 360
    static let popoverMaxHeight: CGFloat = 560
    /// Width reserved for the disclosure triangle; the lattice guide runs through its center.
    static let disclosureWidth: CGFloat = 12
    static let checkboxSize: CGFloat = 15
    /// Fixed width of the checkbox column, so the title starts at a known x.
    static let checkboxWidth: CGFloat = 18
    /// Gap between the disclosure, checkbox and title in a row.
    static let rowGap: CGFloat = space1 + 2
    static let ringSize: CGFloat = 12
    /// Leading padding of row content inside the popover.
    static let rowLeading: CGFloat = space2

    /// Leading inset of a row's content at `depth` (root = 1).
    static func inset(forDepth depth: Int) -> CGFloat {
        CGFloat(max(depth - 1, 0)) * indent
    }

    /// x where a row's title text starts at `depth`; the notes editor lines up with it.
    static func titleX(forDepth depth: Int) -> CGFloat {
        rowLeading + inset(forDepth: depth) + disclosureWidth + rowGap + checkboxWidth + rowGap
    }

    /// x of the lattice guide that hangs under a parent at `depth`.
    static func guideX(forParentDepth depth: Int) -> CGFloat {
        rowLeading + inset(forDepth: depth) + disclosureWidth / 2
    }
}

extension Color {
    /// Progress/growth accent. Never used for text (UI_DESIGN_SYSTEM §2).
    static let growth = Color("Growth")
    /// Hierarchy guides and ring tracks. Tertiary label rather than separator: separators are
    /// nearly invisible on a dark popover, which hid the lattice.
    static let lattice = Color(nsColor: .tertiaryLabelColor)
}
