import SwiftUI
import TrellisDomain

/// The menu bar item: the Trellis icon, plus a count when the setting is on and the count is above 0.
struct MenuBarLabel: View {
    let store: TaskStore?
    let clock: DayClock
    @AppStorage private var modeRaw: String

    init(store: TaskStore?, clock: DayClock, defaults: UserDefaults) {
        self.store = store
        self.clock = clock
        _modeRaw = AppStorage(wrappedValue: MenuBarCountMode.dueToday.rawValue, SettingsKeys.menuBarCount, store: defaults)
    }

    var body: some View {
        let mode = MenuBarCountMode(rawValue: modeRaw) ?? .dueToday
        let count = Self.countText(store: store, mode: mode, now: clock.now, calendar: .autoupdatingCurrent)
        HStack(spacing: 3) {
            Image("MenuBarIcon")
            if let count {
                Text(count).monospacedDigit()
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Trellis"))
        .accessibilityValue(count.map { Text("\($0) due", comment: "VoiceOver value of the menu bar icon: number of tasks due today or overdue") } ?? Text(""))
    }

    /// The chosen mode; missing or unknown values mean "Due today and overdue".
    static func mode(_ defaults: UserDefaults) -> MenuBarCountMode {
        defaults.string(forKey: SettingsKeys.menuBarCount).flatMap(MenuBarCountMode.init(rawValue:)) ?? .dueToday
    }

    /// Nil when off, when the count is 0, or before the store has loaded.
    static func countText(store: TaskStore?, mode: MenuBarCountMode, now: Date, calendar: Calendar) -> String? {
        guard let store, store.loadState == .ready,
              let value = MenuBarCount.value(tree: store.tree, mode: mode, now: now, calendar: calendar),
              value > 0 else { return nil }
        return value.formatted()
    }
}
