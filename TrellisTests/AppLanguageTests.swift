import XCTest
import TrellisDomain
@testable import Trellis

/// The app passes text in its own language to the domain (BC-I18N-1). Tests run in English (scheme pinned).
@MainActor
final class AppLanguageTests: XCTestCase {
    func test_appLanguage_englishValues() {
        XCTAssertEqual(AppLanguage.defaultCategoryNames, .english)
        XCTAssertEqual(AppLanguage.backupFallbacks, .english)
        let labels = AppLanguage.markdownLabels
        XCTAssertEqual(labels.heading("6 Dec 2026"), "Trellis — 6 Dec 2026")
        XCTAssertEqual(labels.due("8 Dec 2026"), "due 8 Dec 2026")
        XCTAssertEqual(labels.pinned, "pinned")
        XCTAssertEqual(labels.hidden, "hidden")
        XCTAssertEqual(AppLanguage.locale.language.languageCode, "en")
    }

    func test_locale_keepsRegionOfTheMac() {
        XCTAssertEqual(AppLanguage.locale(language: "de", region: "CH").identifier, "de_CH")
        XCTAssertEqual(AppLanguage.locale(language: "pt-BR", region: "US").identifier, "pt-BR")
        XCTAssertEqual(AppLanguage.locale(language: "ja", region: nil).identifier, "ja")
    }

    func test_firstLaunchSeeding_usesAppLanguageNames() async {
        let suite = "AppLanguageTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let repository = InMemoryRepository()
        let names = DefaultCategoryNames(personal: "Privat", work: "Arbeit", projects: "Projekte", learning: "Lernen",
                                         ideas: "Ideen")
        let store = TaskStore(tasks: repository, categories: repository, defaults: defaults, categoryNames: names)
        await store.load()
        await store.persistenceIdle()
        XCTAssertEqual(store.catalog.ordered.map(\.name), ["Privat", "Arbeit", "Projekte", "Lernen", "Ideen"])
    }

    func test_importSummary_isOneTranslatableSentence() {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let line = SystemFileDialogs.summaryLine(taskCount: 1, categoryCount: 3, exportedAt: date)
        XCTAssertEqual(line, "1 task and 3 categories, exported \(date.formatted(date: .abbreviated, time: .shortened)).")
    }
}
