import SwiftUI

/// Draws the hierarchy guides and their growth over the rows (UI_DESIGN_SYSTEM §3).
///
/// The vertical guide fills with growth to the parent's progress; the branch into each completed
/// child turns growth too, so finished subtasks read at a glance.
struct LatticeOverlay: View {
    @Environment(\.theme) private var theme
    let segments: [LatticeSegment]
    /// Row index → frame in the overlay's coordinate space.
    let rowFrames: [Int: CGRect]

    /// Increase Contrast: guides in label colour at 50%, growth 2 pt (UI_DESIGN_SYSTEM §9).
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let increased = contrast == .increased
        let guideColor = increased ? Color(nsColor: .labelColor).opacity(0.5) : Color.lattice
        let growthWidth: CGFloat = increased ? 2 : 1.5
        Canvas { context, _ in
            for segment in segments {
                guard let parent = rowFrames[segment.parentRow],
                      let lastBranch = segment.branches.last,
                      let lastFrame = rowFrames[lastBranch.row] else { continue }
                let x = Tokens.guideX(forParentDepth: segment.depth)
                let branchEnd = x + Tokens.indent - Tokens.disclosureWidth / 2 - 3
                let top = parent.maxY - 5
                let bottom = lastFrame.midY
                let showGrowth = !segment.isContext

                var guide = Path()
                guide.move(to: CGPoint(x: x, y: top))
                guide.addLine(to: CGPoint(x: x, y: bottom))
                var greenBranches = Path()
                for branch in segment.branches {
                    guard let frame = rowFrames[branch.row] else { continue }
                    var line = Path()
                    line.move(to: CGPoint(x: x, y: frame.midY))
                    line.addLine(to: CGPoint(x: branchEnd, y: frame.midY))
                    if showGrowth, branch.isComplete {
                        greenBranches.addPath(line)
                    } else {
                        guide.addPath(line)
                    }
                }
                context.stroke(guide, with: .color(guideColor), lineWidth: 1)

                guard showGrowth else { continue }
                if segment.fraction > 0 {
                    var growth = Path()
                    growth.move(to: CGPoint(x: x, y: top))
                    growth.addLine(to: CGPoint(x: x, y: top + (bottom - top) * segment.fraction))
                    context.stroke(growth, with: .color(theme.growth), style: StrokeStyle(lineWidth: growthWidth, lineCap: .round))
                }
                context.stroke(greenBranches, with: .color(theme.growth), style: StrokeStyle(lineWidth: growthWidth, lineCap: .round))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
