import SwiftUI

/// Settings window. More general settings arrive in the settings milestone.
struct SettingsView: View {
    /// Nil when the task data couldn't be opened.
    let store: TaskStore?
    /// Nil in the unit test host.
    var notifications: (any NotificationCenterClient)?

    var body: some View {
        TabView {
            GeneralSettingsView(defaults: store?.defaults ?? .standard)
                .tabItem { Label("General", systemImage: "gearshape") }
            Group {
                if let store {
                    CategoriesSettingsView(model: CategoriesSettingsModel(store: store))
                } else {
                    Text("Categories are unavailable while your task data can't be opened.")
                        .padding()
                }
            }
            .tabItem { Label("Categories", systemImage: "tag") }
            NotificationSettingsView(model: NotificationSettingsModel(defaults: store?.defaults ?? .standard,
                                                                      center: notifications))
                .tabItem { Label("Notifications", systemImage: "bell") }
        }
        .frame(width: 460, height: 440)
    }
}
