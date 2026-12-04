import XCTest
import TrellisDomain
@testable import Trellis

final class NotificationPreferencesTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "NotificationPreferencesTests.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return UserDefaults(suiteName: name)!
    }

    func test_preferences_defaults() {
        let prefs = NotificationPreferences.load(defaults())
        XCTAssertTrue(prefs.rules.isEnabled)
        XCTAssertEqual(prefs.rules.offsets, [.atDue, nil, nil])
        XCTAssertEqual(prefs.rules.dateOnlyHour, 9)
        XCTAssertEqual(prefs.rules.dateOnlyMinute, 0)
        XCTAssertEqual(prefs.sound, .standard)
        XCTAssertTrue(prefs.showTitles)
    }

    func test_preferences_roundTrip() {
        let store = defaults()
        var prefs = NotificationPreferences.load(store)
        prefs.rules = ReminderRules(isEnabled: false, offsets: [.day1, nil, .minutes5], dateOnlyHour: 7, dateOnlyMinute: 45)
        prefs.sound = .bell
        prefs.showTitles = false
        prefs.save(store)
        XCTAssertEqual(NotificationPreferences.load(store), prefs)
    }

    func test_preferences_garbage_fallsBackToDefaults() {
        let store = defaults()
        store.set("loud", forKey: SettingsKeys.reminderSound)
        store.set([999, 5], forKey: SettingsKeys.reminderOffsets)
        let prefs = NotificationPreferences.load(store)
        XCTAssertEqual(prefs.sound, .standard)
        XCTAssertEqual(prefs.rules.offsets, [nil, .minutes5, nil])
    }
}
