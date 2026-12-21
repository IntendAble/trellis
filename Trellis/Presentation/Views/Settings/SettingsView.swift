import SwiftUI

/// Settings window: General, Categories, Notifications, Shortcuts, About.
struct SettingsView: View {
    /// Nil when the task data couldn't be opened.
    let store: TaskStore?
    /// Nil in the unit test host.
    var notifications: (any NotificationCenterClient)?
    var loginItem: LoginItemClient = SystemLoginItem()
    /// Export and import; nil when the task data couldn't be opened.
    var dataTransfer: DataTransferModel?
    /// The global shortcut (BC-KEY-2); nil in the unit test host.
    var globalShortcut: GlobalShortcutModel?

    var body: some View {
        TabView {
            GeneralSettingsView(defaults: store?.defaults ?? .standard, loginItem: loginItem, globalShortcut: globalShortcut)
                .tabItem { Label("General", systemImage: "gearshape") }
            Group {
                if let store, store.loadState == .ready {
                    CategoriesSettingsView(model: CategoriesSettingsModel(store: store))
                } else if let store, store.loadState == .loading {
                    ProgressView()
                } else {
                    Text("Categories are unavailable while your task data can't be opened.")
                        .padding()
                }
            }
            .tabItem { Label("Categories", systemImage: "tag") }
            NotificationSettingsView(model: NotificationSettingsModel(defaults: store?.defaults ?? .standard,
                                                                      center: notifications))
                .tabItem { Label("Notifications", systemImage: "bell") }
            DataSettingsView(model: dataTransfer)
                .tabItem { Label("Data", systemImage: "externaldrive") }
            ShortcutsSettingsView()
                .tabItem { Label("Shortcuts", systemImage: "keyboard") }
            AboutSettingsView()
                .tabItem { Label("About", systemImage: "info.circle") }
        }
        .frame(width: 480, height: 480)
    }
}
