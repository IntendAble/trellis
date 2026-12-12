import Foundation
import TrellisDomain

/// The settings a backup carries (BC-DATA-1, BC-DATA-3): Settings → General choices and Settings → Notifications.
/// Not included: Open at login (macOS owns it, per Mac), the global shortcut (per Mac and keyboard), notification permission, and UI state such as filters,
/// expanded rows or the walkthrough.
enum BackupSettings {
    /// Every key written to a backup and the only keys accepted from one.
    static let keys: [String] = [
        SettingsKeys.appearance, SettingsKeys.completedDisplay, SettingsKeys.defaultSort,
        SettingsKeys.categoryIndicator, SettingsKeys.menuBarCount, SettingsKeys.accentTheme, SettingsKeys.rowDensity,
        SettingsKeys.remindersEnabled, SettingsKeys.reminderOffsets, SettingsKeys.reminderDateOnlyMinutes,
        SettingsKeys.reminderSound, SettingsKeys.reminderShowTitles,
    ]

    /// The settings in effect, defaults included, so restoring on another Mac reproduces them exactly.
    static func capture(_ defaults: UserDefaults) -> [String: BackupSettingValue] {
        let prefs = NotificationPreferences.load(defaults)
        return [
            SettingsKeys.appearance: .string(AppearanceMode.load(defaults).rawValue),
            SettingsKeys.completedDisplay: .string(string(defaults, SettingsKeys.completedDisplay, CompletedDisplay.showInPlace)),
            SettingsKeys.defaultSort: .string(string(defaults, SettingsKeys.defaultSort, TaskSort.custom)),
            SettingsKeys.categoryIndicator: .string(CategoryIndicatorStyle.load(defaults).rawValue),
            SettingsKeys.menuBarCount: .string(string(defaults, SettingsKeys.menuBarCount, MenuBarCountMode.dueToday)),
            SettingsKeys.accentTheme: .string(AccentTheme.load(defaults).rawValue),
            SettingsKeys.rowDensity: .string(RowDensity.load(defaults).rawValue),
            SettingsKeys.remindersEnabled: .bool(prefs.rules.isEnabled),
            SettingsKeys.reminderOffsets: .ints(prefs.rules.offsets.map { $0?.rawValue ?? -1 }),
            SettingsKeys.reminderDateOnlyMinutes: .int(prefs.rules.dateOnlyHour * 60 + prefs.rules.dateOnlyMinute),
            SettingsKeys.reminderSound: .string(prefs.sound.rawValue),
            SettingsKeys.reminderShowTitles: .bool(prefs.showTitles),
        ]
    }

    /// Writes each known, valid setting; anything else (unknown key, wrong type, value this version doesn't know)
    /// is skipped and keeps the current value. Returns how many were applied.
    @discardableResult
    static func apply(_ settings: [String: BackupSettingValue], to defaults: UserDefaults) -> Int {
        var applied = 0
        for key in keys {
            guard let value = settings[key], let stored = validated(value, for: key) else { continue }
            defaults.set(stored, forKey: key)
            applied += 1
        }
        return applied
    }

    private static func validated(_ value: BackupSettingValue, for key: String) -> Any? {
        switch (key, value) {
        case (SettingsKeys.appearance, .string(let raw)): AppearanceMode(rawValue: raw).map { _ in raw }
        case (SettingsKeys.completedDisplay, .string(let raw)): CompletedDisplay(rawValue: raw).map { _ in raw }
        case (SettingsKeys.defaultSort, .string(let raw)): TaskSort(rawValue: raw).map { _ in raw }
        case (SettingsKeys.categoryIndicator, .string(let raw)): CategoryIndicatorStyle(rawValue: raw).map { _ in raw }
        case (SettingsKeys.menuBarCount, .string(let raw)): MenuBarCountMode(rawValue: raw).map { _ in raw }
        case (SettingsKeys.accentTheme, .string(let raw)): AccentTheme(rawValue: raw).map { _ in raw }
        case (SettingsKeys.rowDensity, .string(let raw)): RowDensity(rawValue: raw).map { _ in raw }
        case (SettingsKeys.reminderSound, .string(let raw)): ReminderSound(rawValue: raw).map { _ in raw }
        case (SettingsKeys.remindersEnabled, .bool(let flag)), (SettingsKeys.reminderShowTitles, .bool(let flag)): flag
        case (SettingsKeys.reminderDateOnlyMinutes, .int(let minutes)): (0..<24 * 60).contains(minutes) ? minutes : nil
        case (SettingsKeys.reminderOffsets, .ints(let offsets)):
            offsets.count == NotificationPreferences.slotCount
                && offsets.allSatisfy { $0 == -1 || ReminderOffset(rawValue: $0) != nil } ? offsets : nil
        default: nil
        }
    }

    private static func string<Value: RawRepresentable>(_ defaults: UserDefaults, _ key: String, _ fallback: Value) -> String
        where Value.RawValue == String {
        defaults.string(forKey: key).flatMap(Value.init(rawValue:))?.rawValue ?? fallback.rawValue
    }
}
