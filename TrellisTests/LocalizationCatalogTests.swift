import XCTest
@testable import Trellis

/// Every string ships in every language, with the same placeholders and the plural forms each language needs
/// (BC-I18N-1). Reads the catalog source, so a failure names the key.
final class LocalizationCatalogTests: XCTestCase {
    static let languages = ["de", "fr", "es", "it", "pt-BR", "ja", "ko", "zh-Hans", "zh-Hant", "nl", "ru", "pl", "tr",
                            "sv", "uk", "hi", "si", "ta"]

    /// CLDR plural categories a translation must provide.
    static func pluralCategories(_ language: String) -> Set<String> {
        switch language {
        case "ru", "uk", "pl": ["one", "few", "many", "other"]
        case "ja", "ko", "zh-Hans", "zh-Hant": ["other"]
        default: ["one", "other"]
        }
    }

    private struct Entry {
        let key: String
        let json: [String: Any]
        var english: [String] {
            if let plural = Self.plural(json["localizations"].flatMap { ($0 as? [String: Any])?["en"] }) {
                return Array(plural.values)
            }
            return [Self.value(json["localizations"].flatMap { ($0 as? [String: Any])?["en"] }) ?? key]
        }
        var englishIsPlural: Bool { Self.plural((json["localizations"] as? [String: Any])?["en"]) != nil }

        func localization(_ language: String) -> Any? { (json["localizations"] as? [String: Any])?[language] }

        static func plural(_ localization: Any?) -> [String: String]? {
            guard let variations = (localization as? [String: Any])?["variations"] as? [String: Any],
                  let plural = variations["plural"] as? [String: Any] else { return nil }
            return plural.compactMapValues { value($0) }
        }

        static func value(_ localization: Any?) -> String? {
            ((localization as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String
        }
    }

    private func entries() throws -> [Entry] {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Trellis/Resources/Localizable.xcstrings")
        let root = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let strings = try XCTUnwrap(root["strings"] as? [String: [String: Any]])
        return strings.filter { $0.value["shouldTranslate"] as? Bool != false }.map { Entry(key: $0.key, json: $0.value) }
            .sorted { $0.key < $1.key }
    }

    /// Placeholders as (position, kind), numbering unpositioned ones in order; `%%` is not one.
    static func placeholders(_ text: String) -> [String] {
        let pattern = try! NSRegularExpression(pattern: "%(?:(\\d+)\\$)?(lld|ld|d|@|f)")
        var next = 0
        return pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            let kind = String(text[Range(match.range(at: 2), in: text)!])
            let position: Int
            if let range = Range(match.range(at: 1), in: text) { position = Int(text[range])! } else {
                next += 1
                position = next
            }
            return "\(position)\(kind == "ld" || kind == "d" ? "lld" : kind)"
        }.sorted()
    }

    func test_catalog_everyKeyHasAllLanguages() throws {
        var missing: [String] = []
        for entry in try entries() {
            for language in Self.languages {
                let localization = entry.localization(language)
                let texts = Entry.plural(localization).map { Array($0.values) } ?? Entry.value(localization).map { [$0] } ?? []
                if texts.isEmpty || texts.contains(where: \.isEmpty) { missing.append("\(language): \(entry.key)") }
            }
        }
        XCTAssertEqual(missing.count, 0, "Missing translations:\n" + missing.prefix(40).joined(separator: "\n"))
    }

    func test_catalog_placeholdersMatchEnglish() throws {
        var wrong: [String] = []
        for entry in try entries() {
            let expected = Self.placeholders(entry.english.first ?? entry.key)
            for language in Self.languages {
                let localization = entry.localization(language)
                let texts = Entry.plural(localization).map { Array($0.values) } ?? Entry.value(localization).map { [$0] } ?? []
                for text in texts where Self.placeholders(text) != expected {
                    wrong.append("\(language): \(entry.key) → \(text)")
                }
            }
        }
        XCTAssertEqual(wrong.count, 0, "Placeholders differ:\n" + wrong.prefix(40).joined(separator: "\n"))
    }

    func test_catalog_pluralsHaveRequiredCategories() throws {
        var wrong: [String] = []
        for entry in try entries() where entry.englishIsPlural {
            for language in Self.languages {
                let forms = Set(Entry.plural(entry.localization(language))?.keys.map { $0 } ?? [])
                if !Self.pluralCategories(language).isSubset(of: forms) {
                    wrong.append("\(language): \(entry.key) has \(forms.sorted())")
                }
            }
        }
        XCTAssertEqual(wrong.count, 0, "Plural forms missing:\n" + wrong.prefix(40).joined(separator: "\n"))
    }

    func test_catalog_knownLanguagesShip() {
        let shipped = Set(Bundle.main.localizations)
        XCTAssertTrue(Set(Self.languages + ["en"]).isSubset(of: shipped),
                      "Not in the app bundle: \(Set(Self.languages).subtracting(shipped).sorted())")
    }

    /// One task's VoiceOver state needs singular grammar, unlike the "Completed" filter option, so it has its own keys.
    @MainActor
    func test_catalog_singleTaskStateHasOwnKeys() throws {
        let keys = Set(try entries().map(\.key))
        XCTAssertTrue(keys.isSuperset(of: ["Completed (task state)", "Not completed (task state)"]), "Task-state keys missing")
        XCTAssertEqual(TaskRowView.stateLabel(isCompleted: true), "Completed")
        XCTAssertEqual(TaskRowView.stateLabel(isCompleted: false), "Not completed")
    }

    func test_placeholders_numberUnpositionedAndNormaliseIntegers() {
        XCTAssertEqual(Self.placeholders("Due %@ at %@"), ["1@", "2@"])
        XCTAssertEqual(Self.placeholders("%2$@ の %1$@"), ["1@", "2@"])
        XCTAssertEqual(Self.placeholders("Delete \"%1$@\" and %2$lld subtasks? 100%%"), ["1@", "2lld"])
        XCTAssertEqual(Self.placeholders("%d"), ["1lld"])
    }
}
