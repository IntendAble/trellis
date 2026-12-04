import SwiftUI
import TrellisDomain

extension CategoryColor {
    /// The system colour for this token; adapts to light and dark mode.
    var color: Color {
        switch self {
        case .gray: .gray
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .teal: .teal
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .brown: .brown
        }
    }
}

/// Finder-style colour tag shown right after a task's title.
struct CategoryDot: View {
    let color: CategoryColor
    var size: CGFloat = 7

    var body: some View {
        Circle()
            .fill(color.color)
            .frame(width: size, height: size)
    }
}
