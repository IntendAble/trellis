import Foundation
import TrellisDomain

/// The sound a reminder plays. Chime, Pluck and Bell are files bundled with Trellis.
enum ReminderSound: String, CaseIterable, Sendable {
    case none, standard, chime, pluck, bell

    /// Bundled file name, for the custom sounds.
    var fileName: String? {
        switch self {
        case .none, .standard: return nil
        case .chime: return "Chime.wav"
        case .pluck: return "Pluck.wav"
        case .bell: return "Bell.wav"
        }
    }
}

/// Reminder settings (Settings → Notifications), stored in `UserDefaults`.
struct NotificationPreferences: Equatable, Sendable {
    var rules = ReminderRules()
    var sound: ReminderSound = .standard
    var showTitles = true

    static let slotCount = 3

    static func load(_ defaults: UserDefaults) -> NotificationPreferences {
        var prefs = NotificationPreferences()
        if defaults.object(forKey: SettingsKeys.remindersEnabled) != nil {
            prefs.rules.isEnabled = defaults.bool(forKey: SettingsKeys.remindersEnabled)
        }
        if let raw = defaults.array(forKey: SettingsKeys.reminderOffsets) as? [Int] {
            let slots = raw.prefix(slotCount).map { ReminderOffset(rawValue: $0) }
            prefs.rules.offsets = slots + Array(repeating: nil, count: slotCount - slots.count)
        }
        if defaults.object(forKey: SettingsKeys.reminderDateOnlyMinutes) != nil {
            let minutes = min(max(defaults.integer(forKey: SettingsKeys.reminderDateOnlyMinutes), 0), 24 * 60 - 1)
            prefs.rules.dateOnlyHour = minutes / 60
            prefs.rules.dateOnlyMinute = minutes % 60
        }
        if let raw = defaults.string(forKey: SettingsKeys.reminderSound) {
            prefs.sound = ReminderSound(rawValue: raw) ?? .standard
        }
        if defaults.object(forKey: SettingsKeys.reminderShowTitles) != nil {
            prefs.showTitles = defaults.bool(forKey: SettingsKeys.reminderShowTitles)
        }
        return prefs
    }

    func save(_ defaults: UserDefaults) {
        defaults.set(rules.isEnabled, forKey: SettingsKeys.remindersEnabled)
        defaults.set(rules.offsets.map { $0?.rawValue ?? -1 }, forKey: SettingsKeys.reminderOffsets)
        defaults.set(rules.dateOnlyHour * 60 + rules.dateOnlyMinute, forKey: SettingsKeys.reminderDateOnlyMinutes)
        defaults.set(sound.rawValue, forKey: SettingsKeys.reminderSound)
        defaults.set(showTitles, forKey: SettingsKeys.reminderShowTitles)
    }
}
