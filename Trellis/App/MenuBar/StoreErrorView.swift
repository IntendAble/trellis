import AppKit
import SwiftUI

/// Shown instead of the task list when the store can't be opened or read. Offers no reset on purpose.
struct StoreErrorView: View {
    let message: String
    let storeURL: URL

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "exclamationmark.triangle")
                .font(.title2)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(message)
                .font(.callout)
                .multilineTextAlignment(.center)
            Text(storeURL.path(percentEncoded: false))
                .font(.caption)
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .multilineTextAlignment(.center)
            HStack {
                Button("Show in Finder") {
                    NSWorkspace.shared.activateFileViewerSelecting([existingLocation])
                }
                Button("Quit Trellis") {
                    NSApp.terminate(nil)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
    }

    /// The store file if it exists, otherwise its folder.
    private var existingLocation: URL {
        FileManager.default.fileExists(atPath: storeURL.path(percentEncoded: false))
            ? storeURL
            : storeURL.deletingLastPathComponent()
    }
}
