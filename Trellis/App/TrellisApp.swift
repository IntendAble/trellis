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
        globalShortcut = AppBootstrap.isTestHost ? nil : GlobalShortcutModel(
            defaults: bootstrap.store?.defaults ?? .standard, registrar: CarbonHotKeyRegistrar(),
            onPress: { StatusItemOpener.toggle() })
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
                    StatusItemOpener.open()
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
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(bootstrap: bootstrap, listModel: listModel, dataTransfer: dataTransfer,
                           walkthrough: walkthrough)
        } label: {
            MenuBarLabel(store: bootstrap.store, clock: clock, defaults: bootstrap.store?.defaults ?? .standard)
                .task {
                    if !AppBootstrap.isTestHost {
                        AppearanceMode.load(bootstrap.store?.defaults ?? .standard).apply()
                    }
                    globalShortcut?.start()
                    guard case .ready(let store) = bootstrap else { return }
                    appDelegate.store = store
                    appDelegate.listModel = listModel
                    await store.load()
                    if let scheduler, appDelegate.scheduler == nil {
                        appDelegate.scheduler = scheduler
                        scheduler.start()
                    }
                }
        }
        .menuBarExtraStyle(.window)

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
