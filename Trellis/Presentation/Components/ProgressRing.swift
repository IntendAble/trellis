import SwiftUI
import TrellisDomain

/// Small ring after a collapsed parent's title: lattice track, growth arc.
struct ProgressRing: View {
    @Environment(\.theme) private var theme
    let progress: TaskProgress

    var body: some View {
        ZStack {
            Circle().stroke(Color.lattice, lineWidth: 2)
            Circle()
                .trim(from: 0, to: progress.fraction)
                .stroke(theme.growth, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: Tokens.ringSize, height: Tokens.ringSize)
        .help(Text("Subtasks done: \(progress.completed) of \(progress.total)"))
        .accessibilityElement()
        .accessibilityLabel(Text("Subtasks done: \(progress.completed) of \(progress.total)"))
    }
}
