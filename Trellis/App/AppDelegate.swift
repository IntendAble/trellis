import AppKit
import SwiftUI

/// AppKit hooks the SwiftUI lifecycle doesn't cover.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement already makes Trellis an accessory app; keep it explicit so
        // running from Xcode behaves the same as a launched bundle.
        NSApp.setActivationPolicy(.accessory)
    }

    /// Brings Trellis to the front so a window opened from the menu bar
    /// (Settings) isn't left behind the frontmost app.
    static func activate() {
        NSApp.activate(ignoringOtherApps: true)
    }
}
