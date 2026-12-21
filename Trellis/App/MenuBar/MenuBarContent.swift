import AppKit
import SwiftUI
import TrellisDomain

/// Popover root: header, the task list (or a failure state), footer.
struct MenuBarContent: View {
    let bootstrap: AppBootstrap
    let listModel: TaskListModel?
    var dataTransfer: DataTransferModel?
    var walkthrough: WalkthroughModel?
    /// Settings → General → Accent colour and Row density, handed to every popover view as `\.theme`.
    @AppStorage private var accentRaw: String
    @AppStorage private var densityRaw: String
    @Environment(\.closePopover) private var dismissPopover

    init(bootstrap: AppBootstrap, listModel: TaskListModel?, dataTransfer: DataTransferModel? = nil,
         walkthrough: WalkthroughModel? = nil) {
        self.bootstrap = bootstrap
        self.listModel = listModel
        self.dataTransfer = dataTransfer
        self.walkthrough = walkthrough
        let defaults = bootstrap.store?.defaults ?? .standard
        _accentRaw = AppStorage(wrappedValue: AccentTheme.system.rawValue, SettingsKeys.accentTheme, store: defaults)
        _densityRaw = AppStorage(wrappedValue: RowDensity.standard.rawValue, SettingsKeys.rowDensity, store: defaults)
    }

    private var theme: Theme {
        Theme(accentTheme: AccentTheme(rawValue: accentRaw) ?? .system, density: RowDensity(rawValue: densityRaw) ?? .standard)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            switch bootstrap {
            case .ready:
                if let listModel {
                    ReadyContent(model: listModel, walkthrough: walkthrough)
                }
            case .failed(let message, let storeURL):
                StoreErrorView(message: message, storeURL: storeURL)
            }
        }
        .frame(width: Tokens.popoverWidth)
        .environment(\.theme, theme)
        .tint(theme.accent)
        // The menu bar window is translucent by default; whatever is behind it made rows hard to read.
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// Panels and alerts open after the menu and the popover have closed, so they never sit under the popover.
    private func closePopover(then action: @escaping @MainActor () -> Void) {
        let close = dismissPopover
        DispatchQueue.main.async {
            close()
            DispatchQueue.main.async { action() }
        }
    }

    private var header: some View {
        HStack(spacing: Tokens.space2) {
            Image("MenuBarIcon")
                .foregroundStyle(theme.growth)
                .accessibilityHidden(true)
            Text("Trellis").font(.headline)
            Spacer()
            if case .ready(let store) = bootstrap, store.loadState == .ready, let listModel {
                let count = listModel.dueCount
                if count > 0 || listModel.filters.dueOnly {
                    DueChip(model: listModel, count: count)
                }
            }
            Menu {
                if let dataTransfer, dataTransfer.isAvailable {
                    Menu("Export") {
                        Button("Backup…") { closePopover { dataTransfer.export(.backup) } }
                        Button("Markdown…") { closePopover { dataTransfer.export(.markdown) } }
                        Button("CSV…") { closePopover { dataTransfer.export(.csv) } }
                    }
                    Button("Import backup…") { closePopover { Task { await dataTransfer.importBackup() } } }
                    Divider()
                }
                if let walkthrough {
                    Button("Show walkthrough") { walkthrough.restart() }
                }
                SettingsLink { Text("Settings…") }
                    .simultaneousGesture(TapGesture().onEnded { AppDelegate.activate() })
                Divider()
                Button("Quit Trellis") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "gearshape")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(Text("Settings and quit"))
        }
        .padding(.horizontal, Tokens.space3)
        .padding(.vertical, Tokens.space2 + 2)
    }
}

private struct ReadyContent: View {
    @Bindable var model: TaskListModel
    let walkthrough: WalkthroughModel?
    @Environment(\.openSettings) private var openSettings

    private var store: TaskStore { model.store }
    /// Room for the list or the Hidden area once header, search, filters, footer and (list only) the pinned
    /// section are laid out.
    private var areaMaxHeight: CGFloat { Tokens.popoverMaxHeight - 170 - (isWalkthroughShowing ? walkthroughHeight : 0) }
    /// The walkthrough card shows only once the tasks have loaded.
    private var isWalkthroughShowing: Bool { store.loadState == .ready && walkthrough?.step != nil }
    @State private var walkthroughHeight: CGFloat = 0
    /// The last measured pinned height counts only while the section is on screen; it isn't re-measured
    /// when the section empties.
    private var listMaxHeight: CGFloat { areaMaxHeight - (model.pinnedRows.isEmpty ? 0 : pinnedHeight) }
    @State private var pinnedHeight: CGFloat = 0
    /// Settings → General → Completed tasks; mirrored into the model so the list follows the setting. Read from the
    /// store's defaults explicitly: `.defaultAppStorage` below only reaches child views.
    @AppStorage private var completedDisplayRaw: String

    init(model: TaskListModel, walkthrough: WalkthroughModel?) {
        self.model = model
        self.walkthrough = walkthrough
        _completedDisplayRaw = AppStorage(wrappedValue: CompletedDisplay.showInPlace.rawValue,
                                          SettingsKeys.completedDisplay, store: model.store.defaults)
    }

    var body: some View {
        VStack(spacing: 0) {
            if let message = store.lastError {
                ErrorBanner(message: message) { store.lastError = nil }
            }
            if store.loadState == .ready {
                SearchField(model: model)
                if !model.isShowingHidden, !model.isSearching {
                    FilterBar(model: model)
                }
            }
            Divider()
            if let notice = model.notice {
                ErrorBanner(message: notice, symbol: "info.circle", tint: .secondary, token: model.noticeToken) { model.notice = nil }
            }
            if isWalkthroughShowing, let walkthrough {
                WalkthroughCard(model: walkthrough)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { walkthroughHeight = $0 }
            }
            if model.isShowingHidden, store.loadState == .ready {
                HiddenTasksView(model: model, maxHeight: areaMaxHeight)
            } else if model.isSearching {
                SearchResultsView(model: model, maxHeight: areaMaxHeight)
            } else {
                if store.loadState == .ready {
                    PinnedSection(model: model)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pinnedHeight = $0 }
                }
                content
            }
            Divider()
            footer
        }
        .background { shortcuts }
        .defaultAppStorage(store.defaults)
        // The setting can change while the popover is closed (Settings takes focus): re-read it on appear too.
        .onChange(of: completedDisplayRaw) { _, _ in model.syncSettings() }
        .onAppear { model.syncSettings() }
        .onDisappear { model.popoverDidClose() }
    }

    @ViewBuilder
    private var content: some View {
        switch store.loadState {
        case .loading:
            ProgressView()
                .controlSize(.small)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Tokens.space4 * 2)
        case .failed(let message):
            Text(message)
                .font(.callout)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Tokens.space4 * 2)
        case .ready:
            let isEmpty = model.rows.isEmpty
            if isEmpty, model.draft == nil, model.hasActiveFilters {
                VStack(spacing: Tokens.space2) {
                    Text("No tasks match these filters.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    Button("Clear filters") { model.clearFilters() }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, Tokens.space4 * 2)
            } else if isEmpty, model.draft == nil {
                EmptyStateView()
                    .padding(.vertical, Tokens.space4 * 2)
            } else {
                TaskListView(model: model, maxHeight: listMaxHeight)
            }
        }
    }

    @ViewBuilder
    private var footer: some View {
        if let pending = model.pendingDelete {
            DeleteConfirmationBar(pending: pending, onConfirm: model.confirmDelete, onCancel: model.cancelDelete)
        } else {
            HStack {
                Button {
                    model.beginRootDraft()
                } label: {
                    Label("New task", systemImage: "plus")
                }
                .buttonStyle(.borderless)
                .disabled(store.loadState != .ready)
                Spacer()
                if !model.isShowingHidden, !model.isSearching, model.completedDisplay == .hide,
                   model.activeFilters.completion == .any {
                    let count = model.hiddenCompletedCount
                    if model.revealCompleted {
                        Button("Hide completed") { model.toggleRevealCompleted() }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                    } else if count > 0 {
                        Button("\(count) completed") { model.toggleRevealCompleted() }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                            .help(Text("Show completed tasks until the popover closes"))
                    }
                }
                if !model.isShowingHidden, store.loadState == .ready, model.hiddenCount > 0 {
                    Button("Hidden (\(model.hiddenCount))") { model.showHidden() }
                        .buttonStyle(.borderless)
                        .foregroundStyle(.secondary)
                        .help(Text("Show hidden tasks"))
                }
            }
            .padding(.horizontal, Tokens.space3)
            .padding(.vertical, Tokens.space2)
        }
    }

    /// App-level shortcuts while the popover is key. Hidden; the visible controls carry the labels.
    private var shortcuts: some View {
        ZStack {
            Button("New task") { _ = model.handle(.newTask, textFieldFocused: model.isEditingText) }
                .keyboardShortcut("n", modifiers: .command)
            Button("Add subtask") { _ = model.handle(.newSubtask, textFieldFocused: model.isEditingText) }
                .keyboardShortcut("n", modifiers: [.command, .shift])
            Button("Delete") { _ = model.handle(.delete, textFieldFocused: false) }
                .keyboardShortcut(.delete, modifiers: .command)
                .disabled(model.isEditingText || model.selection == nil)
            Button("Notes") { _ = model.handle(.toggleNotes, textFieldFocused: model.isEditingText) }
                .keyboardShortcut("i", modifiers: .command)
            Button("Due date") { _ = model.handle(.editDue, textFieldFocused: model.isEditingText) }
                .keyboardShortcut("d", modifiers: .command)
            // ⌥1…⌥9 / ⌥0 set the selected task's category. Off while typing anywhere, so ⌥ keeps typing ¡™£….
            ForEach(0...9, id: \.self) { number in
                Button("Category \(number)") { _ = model.handle(.setCategory(number), textFieldFocused: false) }
                    .keyboardShortcut(KeyEquivalent(Character("\(number)")), modifiers: .option)
                    .disabled(model.isEditingText || model.isSearching || model.isShowingHidden)
            }
            Button("Search") { model.focusSearch() }
                .keyboardShortcut("f", modifiers: .command)
            Button("Undo") { _ = model.handle(.undo, textFieldFocused: false) }
                .keyboardShortcut("z", modifiers: .command)
                .disabled(model.isEditingText || !store.canUndo)
            Button("Redo") { _ = model.handle(.redo, textFieldFocused: false) }
                .keyboardShortcut("z", modifiers: [.command, .shift])
                .disabled(model.isEditingText || !store.canRedo)
            Button("Settings…") {
                AppDelegate.activate()
                openSettings()
            }
            .keyboardShortcut(",", modifiers: .command)
            Button("Quit Trellis") { NSApp.terminate(nil) }
                .keyboardShortcut("q", modifiers: .command)
        }
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }
}

/// "3 due" in the header: open tasks due today or overdue. Clicking it toggles the Due filter.
private struct DueChip: View {
    let model: TaskListModel
    let count: Int

    var body: some View {
        let isOn = model.filters.dueOnly
        Button {
            model.clearSearch()
            model.showList()
            model.setDueOnly(!isOn)
        } label: {
            Text("\(count) due", comment: "Filter chip: number of tasks due today or overdue. Keep it short.")
                .font(.caption.weight(.medium).monospacedDigit())
                .foregroundStyle(isOn ? Color.white : Color(nsColor: .systemRed))
                .padding(.horizontal, Tokens.space2)
                .padding(.vertical, 2)
                .background(Capsule().fill(isOn ? Color(nsColor: .systemRed) : Color(nsColor: .systemRed).opacity(0.12)))
        }
        .buttonStyle(.plain)
        .help(isOn ? Text("Show all tasks") : Text("Show tasks due today and overdue"))
        .accessibilityLabel(Text("\(count) tasks due today or overdue"))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
