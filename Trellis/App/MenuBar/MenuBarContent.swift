import OSLog
import SwiftUI

private let logger = Logger(subsystem: "app.trellis", category: "MenuBar")

/// Popover root. Until the core UI milestone it shows a task count and the lifecycle probes (ADR 0005).
struct MenuBarContent: View {
    let bootstrap: AppBootstrap

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            header
            switch bootstrap {
            case .ready(let store):
                ReadyContent()
                    .environment(store)
            case .failed(let message, let storeURL):
                StoreErrorView(message: message, storeURL: storeURL)
            }
        }
        .padding(12)
        .frame(width: 360)
    }

    private var header: some View {
        HStack {
            Image("MenuBarIcon")
                .accessibilityHidden(true)
            Text("Trellis").font(.headline)
            Spacer()
            SettingsLink {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.borderless)
            .simultaneousGesture(TapGesture().onEnded { AppDelegate.activate() })
            .help("Settings")
            .accessibilityLabel("Settings")
        }
    }
}

private struct ReadyContent: View {
    @Environment(TaskStore.self) private var store
    @State private var searchText = ""
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Search", text: $searchText)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
            switch store.loadState {
            case .loading:
                ProgressView().controlSize(.small)
            case .ready:
                Text("^[\(store.tree.allTasks.count) task](inflect: true)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            case .failed(let message):
                Text(message)
                    .font(.callout)
            }
            shortcutProbes
        }
        .task {
            if store.loadState == .loading { await store.load() }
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
