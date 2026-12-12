import SwiftUI
import XCTest
@testable import Trellis

final class ThemeTests: XCTestCase {
    private func defaults() -> UserDefaults {
        let name = "ThemeTests.\(UUID().uuidString)"
        addTeardownBlock { UserDefaults().removePersistentDomain(forName: name) }
        return UserDefaults(suiteName: name)!
    }

    func test_accentTheme_defaultsToSystem_readsSaved_ignoresGarbage() {
        let store = defaults()
        XCTAssertEqual(AccentTheme.load(store), .system)
        store.set("purple", forKey: SettingsKeys.accentTheme)
        XCTAssertEqual(AccentTheme.load(store), .purple)
        store.set("neon", forKey: SettingsKeys.accentTheme)
        XCTAssertEqual(AccentTheme.load(store), .system)
    }

    func test_accentTheme_order_matchesSettingsSwatches() {
        XCTAssertEqual(AccentTheme.allCases, [.system, .green, .blue, .purple, .pink, .orange, .graphite])
    }

    func test_accentTheme_system_keepsMacAccentAndTrellisGreen() {
        XCTAssertEqual(AccentTheme.system.accent, Color.accentColor)
        XCTAssertEqual(AccentTheme.system.growth, Color("Growth"))
    }

    func test_accentTheme_eachHasDistinctTitle() {
        XCTAssertEqual(Set(AccentTheme.allCases.map(\.title)).count, AccentTheme.allCases.count)
    }

    func test_rowDensity_defaultsToStandard_heights() {
        let store = defaults()
        XCTAssertEqual(RowDensity.load(store), .standard)
        store.set("roomy", forKey: SettingsKeys.rowDensity)
        XCTAssertEqual(RowDensity.load(store), .roomy)
        store.set("tiny", forKey: SettingsKeys.rowDensity)
        XCTAssertEqual(RowDensity.load(store), .standard)
        XCTAssertEqual(RowDensity.allCases.map(\.rowHeight), [24, Tokens.rowHeight, 34])
        XCTAssertEqual(Tokens.rowHeight, 28, "Standard keeps the original row height")
    }

    func test_theme_loadsBothSettings() {
        let store = defaults()
        store.set("blue", forKey: SettingsKeys.accentTheme)
        store.set("compact", forKey: SettingsKeys.rowDensity)
        XCTAssertEqual(Theme.load(store), Theme(accentTheme: .blue, density: .compact))
        XCTAssertEqual(Theme.load(store).rowHeight, 24)
        XCTAssertEqual(Theme(), Theme.load(defaults()), "the environment default matches unset settings")
    }

    func test_backup_carriesAccentAndDensity_rejectsUnknownValues() {
        let source = defaults()
        source.set("orange", forKey: SettingsKeys.accentTheme)
        source.set("roomy", forKey: SettingsKeys.rowDensity)
        let captured = BackupSettings.capture(source)
        XCTAssertEqual(captured[SettingsKeys.accentTheme], .string("orange"))
        XCTAssertEqual(captured[SettingsKeys.rowDensity], .string("roomy"))

        let target = defaults()
        BackupSettings.apply(captured, to: target)
        XCTAssertEqual(Theme.load(target), Theme(accentTheme: .orange, density: .roomy))

        let other = defaults()
        let applied = BackupSettings.apply([SettingsKeys.accentTheme: .string("neon"),
                                            SettingsKeys.rowDensity: .string("tiny")], to: other)
        XCTAssertEqual(applied, 0)
        XCTAssertNil(other.string(forKey: SettingsKeys.accentTheme))
    }

    func test_backup_leavesOutGlobalShortcut() {
        XCTAssertFalse(BackupSettings.keys.contains(SettingsKeys.globalShortcut))
    }
}
