import SwiftUI
import TrellisDomain

/// Settings → General.
struct GeneralSettingsView: View {
    @AppStorage private var menuBarCount: String
    @AppStorage private var categoryIndicator: String

    init(defaults: UserDefaults) {
        _categoryIndicator = AppStorage(wrappedValue: CategoryIndicatorStyle.trailingDot.rawValue,
                                        SettingsKeys.categoryIndicator, store: defaults)
        _menuBarCount = AppStorage(wrappedValue: MenuBarCountMode.dueToday.rawValue, SettingsKeys.menuBarCount, store: defaults)
    }

    var body: some View {
        Form {
            Picker("Category colour", selection: $categoryIndicator) {
                ForEach(CategoryIndicatorStyle.allCases, id: \.self) { style in
                    Text(style.title).tag(style.rawValue)
                }
            }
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
