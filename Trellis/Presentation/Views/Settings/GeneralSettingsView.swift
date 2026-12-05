import SwiftUI
import TrellisDomain

/// Settings → General.
struct GeneralSettingsView: View {
    @AppStorage private var appearance: String
    @AppStorage private var completedDisplay: String
    @AppStorage private var defaultSort: String
    @AppStorage private var menuBarCount: String
    @AppStorage private var categoryIndicator: String
    @State private var launchAtLogin: LaunchAtLoginModel

    init(defaults: UserDefaults, loginItem: LoginItemClient) {
        _appearance = AppStorage(wrappedValue: AppearanceMode.system.rawValue, SettingsKeys.appearance, store: defaults)
        _completedDisplay = AppStorage(wrappedValue: CompletedDisplay.showInPlace.rawValue, SettingsKeys.completedDisplay,
                                       store: defaults)
        _defaultSort = AppStorage(wrappedValue: TaskSort.custom.rawValue, SettingsKeys.defaultSort, store: defaults)
        _categoryIndicator = AppStorage(wrappedValue: CategoryIndicatorStyle.trailingDot.rawValue,
                                        SettingsKeys.categoryIndicator, store: defaults)
        _menuBarCount = AppStorage(wrappedValue: MenuBarCountMode.dueToday.rawValue, SettingsKeys.menuBarCount, store: defaults)
        _launchAtLogin = State(initialValue: LaunchAtLoginModel(client: loginItem))
    }

    var body: some View {
        Form {
            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppearanceMode.allCases, id: \.self) { mode in
                        Text(mode.title).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: appearance) { _, raw in (AppearanceMode(rawValue: raw) ?? .system).apply() }
                launchAtLoginRow
            }
            Section {
                Picker("Completed tasks", selection: $completedDisplay) {
                    Text("Show in place").tag(CompletedDisplay.showInPlace.rawValue)
                    Text("Hide").tag(CompletedDisplay.hide.rawValue)
                }
                Picker("Default sort", selection: $defaultSort) {
                    ForEach(TaskSort.allCases, id: \.self) { sort in
                        Text(FilterBar.title(for: sort)).tag(sort.rawValue)
                    }
                }
                Picker("Category colour", selection: $categoryIndicator) {
                    ForEach(CategoryIndicatorStyle.allCases, id: \.self) { style in
                        Text(style.title).tag(style.rawValue)
                    }
                }
            } footer: {
                Text("Hidden completed tasks are one click away under \u{201C}N completed\u{201D} in the popover. The default sort applies each time Trellis starts.")
            }
            Section {
                Picker("Menu bar count", selection: $menuBarCount) {
                    Text("Due today and overdue").tag(MenuBarCountMode.dueToday.rawValue)
                    Text("All open tasks").tag(MenuBarCountMode.open.rawValue)
                    Text("Off").tag(MenuBarCountMode.off.rawValue)
                }
            } footer: {
                Text("Shown next to the Trellis icon when it's above zero.")
            }
        }
        .formStyle(.grouped)
        .onAppear { launchAtLogin.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            launchAtLogin.refresh()
        }
    }

    @ViewBuilder
    private var launchAtLoginRow: some View {
        Toggle("Open at login", isOn: Binding(get: { launchAtLogin.isEnabled }, set: { launchAtLogin.setEnabled($0) }))
        if launchAtLogin.needsApproval {
            HStack {
                Text("Allow Trellis in Login Items to finish.")
                    .foregroundStyle(.secondary)
                Spacer()
                Button("Open Login Items") { launchAtLogin.openSystemSettings() }
            }
            .font(.callout)
        }
        if let message = launchAtLogin.errorMessage {
            Text(message)
                .font(.callout)
                .foregroundStyle(.red)
        }
    }
}
