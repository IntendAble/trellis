import SwiftUI

@main
struct TrellisApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let bootstrap = AppBootstrap.forCurrentProcess()

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(bootstrap: bootstrap)
        } label: {
            Image("MenuBarIcon")
                .accessibilityLabel("Trellis")
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
        }
    }
}
