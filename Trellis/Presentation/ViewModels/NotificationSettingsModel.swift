import Foundation
import Observation
import TrellisDomain

/// Settings → Notifications. Every change is saved at once; the reminder scheduler reacts to the saved defaults.
@MainActor
@Observable
final class NotificationSettingsModel {
    var prefs: NotificationPreferences {
        didSet { if prefs != oldValue { prefs.save(defaults) } }
    }
    /// Nil until checked (or when notifications aren't available in this process).
    private(set) var authorization: AuthorizationState?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let center: (any NotificationCenterClient)?

    init(defaults: UserDefaults, center: (any NotificationCenterClient)?) {
        self.defaults = defaults
        self.center = center
        prefs = NotificationPreferences.load(defaults)
    }

    /// Re-reads the saved settings (they may have been restored from a backup while Settings was open).
    func reload() {
        let saved = NotificationPreferences.load(defaults)
        if saved != prefs { prefs = saved }
    }

    static let offsetChoices: [ReminderOffset?] = [nil] + ReminderOffset.allCases.map { $0 }

    static func title(for offset: ReminderOffset?) -> String {
        switch offset {
        case nil: return String(localized: "None")
        case .atDue?: return String(localized: "At due time")
        case .minutes5?: return String(localized: "5 minutes before")
        case .minutes15?: return String(localized: "15 minutes before")
        case .minutes30?: return String(localized: "30 minutes before")
        case .hour1?: return String(localized: "1 hour before")
        case .day1?: return String(localized: "1 day before")
        case .days2?: return String(localized: "2 days before")
        case .week1?: return String(localized: "1 week before")
        }
    }

    static func title(for sound: ReminderSound) -> String {
        switch sound {
        case .none: return String(localized: "None")
        case .standard: return String(localized: "Default")
        case .chime: return String(localized: "Chime")
        case .pluck: return String(localized: "Pluck")
        case .bell: return String(localized: "Bell")
        }
    }

    /// The date-only reminder time as a Date today (for a time picker).
    func dateOnlyTime(calendar: Calendar = .autoupdatingCurrent) -> Date {
        calendar.date(bySettingHour: prefs.rules.dateOnlyHour, minute: prefs.rules.dateOnlyMinute, second: 0, of: Date()) ?? Date()
    }

    func setDateOnlyTime(_ date: Date, calendar: Calendar = .autoupdatingCurrent) {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        prefs.rules.dateOnlyHour = parts.hour ?? 9
        prefs.rules.dateOnlyMinute = parts.minute ?? 0
    }

    func refreshAuthorization() async {
        authorization = await center?.authorization()
    }
}
