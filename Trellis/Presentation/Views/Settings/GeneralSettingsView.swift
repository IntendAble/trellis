import SwiftUI
import TrellisDomain

/// Settings → General.
struct GeneralSettingsView: View {
    @AppStorage private var menuBarCount: String

    init(defaults: UserDefaults) {
        _menuBarCount = AppStorage(wrappedValue: MenuBarCountMode.dueToday.rawValue, SettingsKeys.menuBarCount, store: defaults)
    }

    var body: some View {
        Form {
            Picker("Menu bar count", selection: $menuBarCount) {
                Text("Due today and overdue").tag(MenuBarCountMode.dueToday.rawValue)
                Text("All open tasks").tag(MenuBarCountMode.open.rawValue)
                Text("Off").tag(MenuBarCountMode.off.rawValue)
            }
            Text("Shown next to the Trellis icon when it's above zero.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .formStyle(.grouped)
    }
}
