import AppKit
import SwiftUI
import UserNotifications

/// AppKit hooks the SwiftUI lifecycle doesn't cover.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    /// Set once storage is ready, so quitting can wait for queued writes.
    weak var store: TaskStore?
    /// Open editors are saved before quitting.
    weak var listModel: TaskListModel?
    /// Receives notification actions. Actions that arrive earlier wait in `pendingActions`.
    var scheduler: ReminderScheduler? {
        didSet { flushPendingActions() }
    }
    private var pendingActions: [(ReminderAction, UUID)] = []

    func applicationWillFinishLaunching(_ notification: Notification) {
        // The delegate must be set before launch finishes, or a click that launched the app is lost.
        guard !AppBootstrap.isTestHost else { return }
        UNUserNotificationCenter.current().delegate = self
        SystemNotificationCenter().registerCategories()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        // LSUIElement already makes Trellis an accessory app; keep it explicit so
        // running from Xcode behaves the same as a launched bundle.
        NSApp.setActivationPolicy(.accessory)
        installEditMenu()
    }

    /// Text fields get ⌘X/⌘C/⌘V/⌘A/⌘Z through the main menu's Edit items. A menu-bar-only app shows no
    /// menu bar, but the (hidden) main menu still dispatches these key equivalents, so make sure it has them.
    private func installEditMenu() {
        let mainMenu = NSApp.mainMenu ?? NSMenu()
        if mainMenu.items.contains(where: { $0.submenu?.items.contains { $0.action == #selector(NSText.paste(_:)) } == true }) {
            NSApp.mainMenu = mainMenu
            return
        }
        let edit = NSMenu(title: String(localized: "Edit"))
        edit.addItem(withTitle: String(localized: "Undo"), action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: String(localized: "Redo"), action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: String(localized: "Cut"), action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: String(localized: "Copy"), action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: String(localized: "Paste"), action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: String(localized: "Select All"), action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        let editItem = NSMenuItem(title: String(localized: "Edit"), action: nil, keyEquivalent: "")
        editItem.submenu = edit
        mainMenu.addItem(editItem)
        NSApp.mainMenu = mainMenu
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard store != nil else { return .terminateNow }
        finishPendingWrites {
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }

    /// Waits for every queued write, then continues (BC-APP-1: quitting never drops the last change).
    /// Queued writes finish first, so a recovery they trigger is over before typed text is committed (a commit
    /// during recovery would be refused and the text lost).
    func finishPendingWrites(then completion: @escaping @MainActor () -> Void) {
        let store = self.store
        Task { @MainActor [weak self] in
            await store?.persistenceIdle()
            // Posted synchronously on the main thread: open editors elsewhere (Settings) save their text now.
            NotificationCenter.default.post(name: .trellisWillQuit, object: nil)
            self?.listModel?.commitOpenEditors()
            await store?.persistenceIdle()
            completion()
        }
    }

    private func route(_ action: ReminderAction, _ taskID: UUID) {
        guard let scheduler else {
            pendingActions.append((action, taskID))
            return
        }
        Task { await scheduler.handle(action: action, taskID: taskID) }
    }

    private func flushPendingActions() {
        let queued = pendingActions
        pendingActions = []
        for (action, id) in queued { route(action, id) }
    }

    /// Brings Trellis to the front so a window opened from the menu bar
    /// (Settings) isn't left behind the frontmost app.
    static func activate() {
        NSApp.activate(ignoringOtherApps: true)
    }
}

extension AppDelegate: UNUserNotificationCenterDelegate {
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let action: ReminderAction
        switch response.actionIdentifier {
        case SystemNotificationCenter.markDoneAction: action = .markDone
        case SystemNotificationCenter.snoozeAction: action = .snooze
        case UNNotificationDefaultActionIdentifier: action = .open
        default: return
        }
        guard let raw = response.notification.request.content.userInfo["taskID"] as? String,
              let taskID = UUID(uuidString: raw) else { return }
        await route(action, taskID)
    }

    /// Show reminders even while Trellis is the active app (the popover is open).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

extension Notification.Name {
    /// Trellis is about to quit: save anything being typed. Posted on the main thread before the final writes.
    static let trellisWillQuit = Notification.Name("app.trellis.willQuit")
}
