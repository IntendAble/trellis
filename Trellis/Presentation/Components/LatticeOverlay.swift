import SwiftUI

/// Draws the hierarchy guides and their growth fill over the rows (UI_DESIGN_SYSTEM §3).
struct LatticeOverlay: View {
    let segments: [LatticeSegment]
    /// Row index → frame in the overlay's coordinate space.
    let rowFrames: [Int: CGRect]
    let rowDepths: [Int]

    var body: some View {
        Canvas { context, _ in
            for segment in segments {
                guard let parent = rowFrames[segment.parentRow] else { continue }
                let x = Tokens.guideX(forParentDepth: segment.depth)
                let children = (segment.parentRow + 1...segment.lastRow).filter {
                    rowDepths.indices.contains($0) && rowDepths[$0] == segment.depth + 1
                }
                guard let lastChild = children.last, let lastFrame = rowFrames[lastChild] else { continue }

                let top = parent.maxY - 5
                let bottom = lastFrame.midY
                var guide = Path()
                guide.move(to: CGPoint(x: x, y: top))
                guide.addLine(to: CGPoint(x: x, y: bottom))
                for child in children {
                    guard let frame = rowFrames[child] else { continue }
                    guide.move(to: CGPoint(x: x, y: frame.midY))
                    guide.addLine(to: CGPoint(x: x + Tokens.indent - Tokens.disclosureWidth / 2 - 3, y: frame.midY))
                }
                context.stroke(guide, with: .color(.lattice), lineWidth: 1)

                if !segment.isContext, segment.fraction > 0 {
                    var growth = Path()
                    growth.move(to: CGPoint(x: x, y: top))
                    growth.addLine(to: CGPoint(x: x, y: top + (bottom - top) * segment.fraction))
                    context.stroke(growth, with: .color(.growth), style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
