import Foundation
import TrellisDomain

/// What the menu bar item shows: the Trellis icon, plus a count when the setting is on and the count is above 0.
enum MenuBarLabel {
    /// The chosen mode; missing or unknown values mean "Due today and overdue".
    static func mode(_ defaults: UserDefaults) -> MenuBarCountMode {
        defaults.string(forKey: SettingsKeys.menuBarCount).flatMap(MenuBarCountMode.init(rawValue:)) ?? .dueToday
    }

    /// Nil when off, when the count is 0, or before the store has loaded.
    @MainActor
    static func countText(store: TaskStore?, mode: MenuBarCountMode, now: Date, calendar: Calendar) -> String? {
        guard let store, store.loadState == .ready,
              let value = MenuBarCount.value(tree: store.tree, mode: mode, now: now, calendar: calendar),
              value > 0 else { return nil }
        return value.formatted()
    }
}
