import AppKit
import SwiftUI

/// Settings → About: name, version, licence, and a link to the translation guide (BC-SET-2).
struct AboutSettingsView: View {
    var bundle: Bundle = .main

    /// The contributor guide for translations; opens in the default browser (Trellis has no network code).
    static let translationGuideURL = URL(string: "https://github.com/IntendAble/trellis/blob/main/docs/TRANSLATING.md")!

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
            Link(String(localized: "Help translate Trellis", comment: "About: link to the guide for improving translations"),
                 destination: Self.translationGuideURL)
                .font(.callout)
                .padding(.top, Tokens.space2)
                .help(Self.translationGuideURL.absoluteString)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(Tokens.space4)
    }
}
