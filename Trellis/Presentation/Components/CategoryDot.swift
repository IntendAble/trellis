import SwiftUI
import TrellisDomain

extension CategoryColor {
    /// The colour's name, for help tags and VoiceOver.
    var title: String {
        switch self {
        case .gray: String(localized: "Gray", comment: "Category colour name")
        case .red: String(localized: "Red", comment: "Category colour name")
        case .orange: String(localized: "Orange", comment: "Category colour name")
        case .yellow: String(localized: "Yellow", comment: "Category colour name")
        case .green: String(localized: "Green", comment: "Category colour name")
        case .mint: String(localized: "Mint", comment: "Category colour name")
        case .teal: String(localized: "Teal", comment: "Category colour name")
        case .blue: String(localized: "Blue", comment: "Category colour name")
        case .indigo: String(localized: "Indigo", comment: "Category colour name")
        case .purple: String(localized: "Purple", comment: "Category colour name")
        case .pink: String(localized: "Pink", comment: "Category colour name")
        case .brown: String(localized: "Brown", comment: "Category colour name")
        }
    }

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

    /// Width of the trailing dot column, reserved on every row; also the dot button's hit area.
    static let columnWidth: CGFloat = 16
    /// Width of the leading bar style.
    static let barWidth: CGFloat = 3

    var body: some View {
        Circle()
            .fill(color.color)
            .frame(width: size, height: size)
    }
}

/// Where a row shows its category colour (Settings → General).
enum CategoryIndicatorStyle: String, CaseIterable, Sendable {
    /// A dot in a fixed column at the right edge of the row (default).
    case trailingDot
    /// The checkbox ring takes the category colour.
    case checkbox
    /// A thin bar at the row's left edge.
    case leadingBar

    static func load(_ defaults: UserDefaults) -> CategoryIndicatorStyle {
        defaults.string(forKey: SettingsKeys.categoryIndicator).flatMap(Self.init(rawValue:)) ?? .trailingDot
    }

    var title: String {
        switch self {
        case .trailingDot: String(localized: "Dot at the right")
        case .checkbox: String(localized: "Checkbox colour")
        case .leadingBar: String(localized: "Bar at the left")
        }
    }
}
