import AppKit
import SwiftUI

/// Settings → About: name, version, licence.
struct AboutSettingsView: View {
    var bundle: Bundle = .main

    static func versionText(_ info: [String: Any]?) -> String {
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return String(localized: "Version \(version) (\(build))")
    }

    var body: some View {
        VStack(spacing: Tokens.space2) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 72, height: 72)
                .accessibilityHidden(true)
            Text("Trellis")
                .font(.title2.weight(.semibold))
            Text("A little structure for everything on your mind.")
                .foregroundStyle(.secondary)
            Text(Self.versionText(bundle.infoDictionary))
                .font(.callout.monospacedDigit())
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
            Divider()
                .frame(width: 200)
                .padding(.vertical, Tokens.space2)
            Text("Open source under the MIT License.")
                .font(.callout)
            Text("Your tasks are stored only on this Mac.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Tokens.space4)
    }
}
