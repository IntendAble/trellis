import SwiftUI

/// Settings window. Tabs are filled in by the settings milestone (M8).
struct SettingsView: View {
    var body: some View {
        TabView {
            Text("General settings arrive in a later milestone.")
                .padding()
                .tabItem { Label("General", systemImage: "gearshape") }
        }
        .frame(width: 420, height: 240)
    }
}
