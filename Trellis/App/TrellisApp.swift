import SwiftUI

@main
struct TrellisApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let bootstrap: AppBootstrap
    /// Owned by the app so selection, expansion and undo survive closing the popover.
    private let listModel: TaskListModel?
    /// Refreshes day-relative values (the menu bar count) at midnight, on clock changes and after wake.
    private let clock: DayClock
    /// Local reminders; nil in the unit test host and when storage failed.
    private let scheduler: ReminderScheduler?
    /// Export and import (Settings → Data, gear menu); nil when storage failed.
    private let dataTransfer: DataTransferModel?
    /// First-start walkthrough in the popover; nil when storage failed and in the unit test host.
    private let walkthrough: WalkthroughModel?
    /// Opens or closes the popover from any app (BC-KEY-2); nil in the unit test host.
    private let globalShortcut: GlobalShortcutModel?

    init() {
        let bootstrap = AppBootstrap.forCurrentProcess()
        self.bootstrap = bootstrap
        let clock = DayClock(workspaceCenter: NSWorkspace.shared.notificationCenter)
        self.clock = clock
        let menuBar = MenuBarHandle()
        globalShortcut = AppBootstrap.isTestHost ? nil : GlobalShortcutModel(
            defaults: bootstrap.store?.defaults ?? .standard, registrar: CarbonHotKeyRegistrar(),
            onPress: { menuBar.controller?.toggle() })
        if case .ready(let store) = bootstrap {
            dataTransfer = DataTransferModel(
                store: store, dialogs: SystemFileDialogs(), backupsDirectory: DataTransferModel.defaultBackupsDirectory,
                appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")
            if !AppBootstrap.isTestHost {
                dataTransfer?.onSettingsRestored = { AppearanceMode.load(store.defaults).apply() }
            }
            walkthrough = AppBootstrap.isTestHost ? nil : WalkthroughModel(defaults: store.defaults)
            let listModel = TaskListModel(store: store, expansion: ExpansionStore(defaults: store.defaults))
            listModel.clock = clock
            listModel.completionLinger = .milliseconds(600)
            self.listModel = listModel
            if AppBootstrap.isTestHost {
                scheduler = nil
            } else {
                let scheduler = ReminderScheduler(store: store, center: SystemNotificationCenter(), defaults: store.defaults)
                scheduler.onMarkDone = { [weak listModel] id in listModel?.completeFromReminder(id) ?? false }
                scheduler.onOpenTask = { [weak listModel] id in
                    listModel?.reveal(id)
                    menuBar.controller?.open()
                }
                listModel.onDueDateSet = { [weak scheduler] in
                    Task { await scheduler?.dueDateWasSet() }
                }
                self.scheduler = scheduler
            }
        } else {
            listModel = nil
            scheduler = nil
            dataTransfer = nil
            walkthrough = nil
        }
        // The unit test host gets no menu bar item: it shares the app's bundle id and would add a second icon.
        guard !AppBootstrap.isTestHost else { return }
        let delegate = appDelegate
        let launch = Launch(menuBar: menuBar, bootstrap: bootstrap, listModel: listModel, clock: clock, scheduler: scheduler,
                            dataTransfer: dataTransfer, walkthrough: walkthrough, globalShortcut: globalShortcut)
        _ = NotificationCenter.default.addObserver(forName: NSApplication.didFinishLaunchingNotification, object: nil,
                                                   queue: .main) { [weak delegate] _ in
            MainActor.assumeIsolated {
                guard let delegate else { return }
                launch.run(delegate: delegate)
            }
        }
    }

    var body: some Scene {
        Settings {
            // Closing Settings releases its views; reopening builds them again (memory).
            ReleasedWhenClosed {
                SettingsView(store: bootstrap.store, notifications: AppBootstrap.isTestHost ? nil : SystemNotificationCenter(),
                             dataTransfer: dataTransfer, globalShortcut: globalShortcut)
            }
            .frame(width: 480, height: 480)
        }
    }
}

/// Startup once launching has finished: the menu bar item, appearance, the global shortcut, loading tasks, reminders.
@MainActor
private struct Launch {
    let menuBar: MenuBarHandle
    let bootstrap: AppBootstrap
    let listModel: TaskListModel?
    let clock: DayClock
    let scheduler: ReminderScheduler?
    let dataTransfer: DataTransferModel?
    let walkthrough: WalkthroughModel?
    let globalShortcut: GlobalShortcutModel?

    func run(delegate: AppDelegate) {
        let defaults = bootstrap.store?.defaults ?? .standard
        AppearanceMode.load(defaults).apply()
        menuBar.controller = MenuBarController(
            content: MenuBarContent(bootstrap: bootstrap, listModel: listModel, dataTransfer: dataTransfer,
                                    walkthrough: walkthrough),
            store: bootstrap.store, clock: clock, defaults: defaults)
        globalShortcut?.start()
        guard case .ready(let store) = bootstrap else { return }
        delegate.store = store
        delegate.listModel = listModel
        Task {
            await store.load()
            if let scheduler {
                delegate.scheduler = scheduler
                scheduler.start()
            }
        }
    }
}

/// Holds the menu bar controller, which exists only after launching; the global shortcut and reminders reach it here.
@MainActor
private final class MenuBarHandle {
    var controller: MenuBarController?
}
