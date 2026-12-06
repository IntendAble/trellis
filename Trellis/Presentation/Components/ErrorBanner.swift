import SwiftUI

/// Slim message under the header. Dismisses itself after 6 seconds unless the pointer is over it.
struct ErrorBanner: View {
    let message: String
    var symbol = "exclamationmark.triangle.fill"
    var tint: Color = .orange
    /// Changing it restarts the 6-second timer (a repeated hint).
    var token = 0
    let onDismiss: () -> Void

    @State private var isHovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.space2) {
            Image(systemName: symbol)
                .foregroundStyle(tint)
                .accessibilityHidden(true)
            Text(message)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                Image(systemName: "xmark").font(.caption.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .accessibilityLabel(Text("Dismiss"))
        }
        .padding(.horizontal, Tokens.space3)
        .padding(.vertical, Tokens.space2)
        .background(tint.opacity(0.1))
        .onHover { isHovering = $0 }
        .task(id: "\(token)|\(message)") {
            repeat {
                try? await Task.sleep(for: .seconds(6))
            } while isHovering && !Task.isCancelled
            if !Task.isCancelled { onDismiss() }
        }
    }
}
