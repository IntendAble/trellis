import SwiftUI

/// Shown when there are no tasks yet.
struct EmptyStateView: View {
    var body: some View {
        VStack(spacing: Tokens.space1) {
            Text("Nothing on your mind yet.")
                .font(.callout.weight(.medium))
            Text("Press ⌘N or click New task to add your first one.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Tokens.space4)
    }
}
