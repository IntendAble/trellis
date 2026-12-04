import SwiftUI
import TrellisDomain

/// Trailing mark for Low priority and above (UI_DESIGN_SYSTEM §5). None shows nothing.
struct PriorityMark: View {
    let priority: TaskPriority

    /// Fixed width so the date column lines up whether or not a row has a mark.
    static let width: CGFloat = 12

    static func symbol(for priority: TaskPriority) -> String? {
        switch priority {
        case .none: nil
        case .low: "arrow.down"
        case .medium: "minus"
        case .high: "exclamationmark"
        case .urgent: "exclamationmark.2"
        }
    }

    static func label(for priority: TaskPriority) -> String? {
        switch priority {
        case .none: nil
        case .low: String(localized: "Low priority")
        case .medium: String(localized: "Medium priority")
        case .high: String(localized: "High priority")
        case .urgent: String(localized: "Urgent priority")
        }
    }

    private var style: AnyShapeStyle {
        switch priority {
        case .high: AnyShapeStyle(Color.orange)
        case .urgent: AnyShapeStyle(Color.red)
        default: AnyShapeStyle(.secondary)
        }
    }

    var body: some View {
        if let symbol = Self.symbol(for: priority) {
            // Set as text in the due label's font so the two share a line box and sit on the same center line.
            Text(Image(systemName: symbol))
                .font(.caption.weight(.bold))
                .foregroundStyle(style)
                .frame(minWidth: Self.width)
                .accessibilityLabel(Text(Self.label(for: priority) ?? ""))
        }
    }
}
