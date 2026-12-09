import XCTest
@testable import TrellisDomain

final class CategoryTagTests: XCTestCase {
    private func category(_ name: String) -> TrellisDomain.Category {
        Category(name: name, symbolName: "tag", color: .blue, createdAt: t0, updatedAt: t0)
    }

    private lazy var work = category("Work")
    private lazy var personal = category("Personal")
    private lazy var side = category("Side projects")
    private lazy var sideline = category("Side")
    private var all: [TrellisDomain.Category] { [work, personal, side, sideline] }

    private func parse(_ text: String) -> CategoryTag.Parsed {
        CategoryTag.parse(text, categories: all)
    }

    func test_parse_tagAtEnd_setsCategoryAndRemovesTag() {
        XCTAssertEqual(parse("Buy milk #work"), .init(title: "Buy milk", categoryID: work.id))
    }

    func test_parse_tagAtStartAndMiddle() {
        XCTAssertEqual(parse("#Work buy milk"), .init(title: "buy milk", categoryID: work.id))
        XCTAssertEqual(parse("Buy #work milk"), .init(title: "Buy milk", categoryID: work.id))
    }

    func test_parse_nameWithSpaces_longestWins() {
        XCTAssertEqual(parse("Plan #side projects"), .init(title: "Plan", categoryID: side.id))
        XCTAssertEqual(parse("Plan #Side"), .init(title: "Plan", categoryID: sideline.id))
    }

    func test_parse_trailingPunctuation() {
        XCTAssertEqual(parse("Call Sam #work."), .init(title: "Call Sam.", categoryID: work.id))
    }

    func test_parse_noMatch_keepsTextExactly() {
        for text in ["Fix #1 bug", "Learn C#", "Issue #42", "a#Work", "Buy  milk #nope "] {
            XCTAssertEqual(parse(text), .init(title: text, categoryID: nil), text)
        }
    }

    func test_parse_prefixOfLongerWord_noMatch() {
        XCTAssertEqual(parse("#Workshop prep"), .init(title: "#Workshop prep", categoryID: nil))
    }

    func test_parse_severalTags_lastWinsAllRemoved() {
        XCTAssertEqual(parse("A #work #personal"), .init(title: "A", categoryID: personal.id))
    }

    func test_parse_onlyTag_leavesTextAlone() {
        XCTAssertEqual(parse("#Work"), .init(title: "#Work", categoryID: nil))
        XCTAssertEqual(parse("  #Work #personal "), .init(title: "  #Work #personal ", categoryID: nil))
    }

    func test_suggestions_partialAtEnd_prefixMatchesInOrder() {
        XCTAssertEqual(CategoryTag.suggestions(for: "Buy #s", categories: all).map(\.name), ["Side projects", "Side"])
        XCTAssertEqual(CategoryTag.suggestions(for: "Buy #side p", categories: all).map(\.name), ["Side projects"])
        XCTAssertEqual(CategoryTag.suggestions(for: "#", categories: all).map(\.name), all.map(\.name))
        let many = (1...7).map { category("C\($0)") }
        XCTAssertEqual(CategoryTag.suggestions(for: "x #", categories: many).count, 5)
    }

    func test_suggestions_noPartialTag_isEmpty() {
        for text in ["Buy milk", "Buy #work done", "C#", "Buy #work ", ""] {
            XCTAssertEqual(CategoryTag.suggestions(for: text, categories: all), [], text)
        }
    }

    func test_complete_replacesPartial() {
        XCTAssertEqual(CategoryTag.complete("Buy #wo", with: work), "Buy #Work ")
        XCTAssertEqual(CategoryTag.complete("#", with: side), "#Side projects ")
    }

    func test_parse_tagFollowedByWordPunctuation_noMatch() {
        for text in ["Fix #work-assistant config", "Return #Work's laptop", "Sync #work/home notes",
                     "Note #work_log", "Learn #work# now", "Ask #work@team"] {
            XCTAssertEqual(parse(text), .init(title: text, categoryID: nil), text)
        }
        XCTAssertEqual(parse("Done, #work!"), .init(title: "Done,!", categoryID: work.id))
        XCTAssertEqual(parse("Call \"#work\""), .init(title: "Call \"#work\"", categoryID: nil), "# after a quote isn't a tag start")
    }
}
