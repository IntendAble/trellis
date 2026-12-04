import SwiftUI
import TrellisDomain

/// The due date on a row: "Fri 17:00", red when overdue.
struct DueLabel: View {
    let display: TaskListModel.DueDisplay
    let isCompleted: Bool
    let isDimmed: Bool

    var body: some View {
        Text(display.text)
            .font(.caption.monospacedDigit())
            .foregroundStyle(Self.style(status: display.status, isCompleted: isCompleted, isDimmed: isDimmed))
            .lineLimit(1)
            .fixedSize()
    }

    /// Red when overdue and still open; tertiary when completed or shown only for context; else secondary.
    static func style(status: DueStatus, isCompleted: Bool, isDimmed: Bool) -> AnyShapeStyle {
        if isCompleted || isDimmed { return AnyShapeStyle(.tertiary) }
        if status == .overdue { return AnyShapeStyle(Color(nsColor: .systemRed)) }
        return AnyShapeStyle(.secondary)
    }
}
