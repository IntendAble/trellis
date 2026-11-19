import OSLog
import SwiftUI

private let logger = Logger(subsystem: "app.trellis", category: "MenuBar")

/// Popover root. Placeholder layout used to verify the menu bar lifecycle (ADR 0005).
struct MenuBarContent: View {
    @State private var searchText = ""
    @State private var selection: Int?
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            TextField("Search", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
            List(0..<30, id: \.self, selection: $selection) { index in
                Text("Placeholder task \(index + 1)")
            }
            .listStyle(.plain)
            .frame(height: 360)
            shortcutProbes
        }
        .padding(12)
        .frame(width: 360)
    }

    private var header: some View {
        HStack {
            Image("MenuBarIcon")
            Text("Trellis").font(.headline)
            Spacer()
            SettingsLink {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .simultaneousGesture(TapGesture().onEnded { AppDelegate.activate() })
            .help("Settings")
        }
    }

    /// Invisible buttons that prove app shortcuts reach the popover (checklist ML-7).
    private var shortcutProbes: some View {
        ZStack {
            Button("New task") { logger.debug("Shortcut: new task") }
                .keyboardShortcut("n", modifiers: .command)
            Button("Find") {
                logger.debug("Shortcut: find")
                searchFocused = true
            }
            .keyboardShortcut("f", modifiers: .command)
            Button("Undo") { logger.debug("Shortcut: undo") }
                .keyboardShortcut("z", modifiers: .command)
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}
