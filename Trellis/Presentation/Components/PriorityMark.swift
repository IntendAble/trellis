import SwiftUI
import TrellisDomain

/// Trailing mark for Low priority and above (UI_DESIGN_SYSTEM §5). None shows nothing.
struct PriorityMark: View {
    let priority: TaskPriority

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
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(style)
                .accessibilityLabel(Text(Self.label(for: priority) ?? ""))
        }
    }
}
