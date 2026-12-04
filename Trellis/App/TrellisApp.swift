import SwiftUI

@main
struct TrellisApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    private let bootstrap: AppBootstrap
    /// Owned by the app so selection, expansion and undo survive closing the popover.
    private let listModel: TaskListModel?
    /// Refreshes day-relative values (the menu bar count) at midnight, on clock changes and after wake.
    private let clock = DayClock(workspaceCenter: NSWorkspace.shared.notificationCenter)

    init() {
        let bootstrap = AppBootstrap.forCurrentProcess()
        self.bootstrap = bootstrap
        if case .ready(let store) = bootstrap {
            listModel = TaskListModel(store: store, expansion: ExpansionStore(defaults: store.defaults))
        } else {
            listModel = nil
        }
    }

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(bootstrap: bootstrap, listModel: listModel)
        } label: {
            MenuBarLabel(store: bootstrap.store, clock: clock, defaults: bootstrap.store?.defaults ?? .standard)
                .task {
                    guard case .ready(let store) = bootstrap else { return }
                    appDelegate.store = store
                    appDelegate.listModel = listModel
                    await store.load()
                }
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(store: bootstrap.store)
        }
    }
}
