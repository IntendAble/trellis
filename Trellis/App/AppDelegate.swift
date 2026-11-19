import AppKit
import SwiftUI

/// AppKit hooks the SwiftUI lifecycle doesn't cover.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set once storage is ready, so quitting can wait for queued writes.
    weak var store: TaskStore?
    /// Open editors are saved before quitting.
    weak var listModel: TaskListModel?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement already makes Trellis an accessory app; keep it explicit so
        // running from Xcode behaves the same as a launched bundle.
        NSApp.setActivationPolicy(.accessory)
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard store != nil else { return .terminateNow }
        finishPendingWrites {
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Waits for every queued write, then continues (BC-APP-1: quitting never drops the last change).
    func finishPendingWrites(then completion: @escaping @MainActor () -> Void) {
        listModel?.commitOpenEditors()
        let store = self.store
        Task { @MainActor in
            await store?.persistenceIdle()
            completion()
        }
    }

    /// Brings Trellis to the front so a window opened from the menu bar
    /// (Settings) isn't left behind the frontmost app.
    static func activate() {
        NSApp.activate(ignoringOtherApps: true)
    }
}
