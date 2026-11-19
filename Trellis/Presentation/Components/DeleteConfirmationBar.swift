import SwiftUI

/// Inline confirmation that replaces the footer. A system dialog could dismiss the menu bar window.
struct DeleteConfirmationBar: View {
    let pending: TaskListModel.PendingDelete
    let onConfirm: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Delete \"\(pending.title)\" and \(pending.descendantCount) subtasks?")
                    .font(.callout.weight(.medium))
                    .lineLimit(2)
                Text("You can undo this with ⌘Z.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            HStack {
                Spacer()
                Button("Cancel", action: onCancel)
                Button("Delete", role: .destructive, action: onConfirm)
                    .tint(.red)
                    .buttonStyle(.borderedProminent)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, Tokens.space3)
        .padding(.vertical, Tokens.space2)
    }
}
