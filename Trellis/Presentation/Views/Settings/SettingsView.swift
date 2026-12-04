import SwiftUI

/// Settings window. General settings arrive in the settings milestone (M9).
struct SettingsView: View {
    /// Nil when the task data couldn't be opened.
    let store: TaskStore?

    var body: some View {
        TabView {
            Text("General settings arrive in a later milestone.")
                .padding()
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
        }
        .frame(width: 460, height: 360)
    }
}
