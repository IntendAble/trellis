import XCTest
@testable import TrellisDomain

final class CategoryCatalogTests: XCTestCase {
    func test_catalog_addDuplicateNameCaseInsensitive_throws() throws {
        var catalog = CategoryCatalog(categories: [])
        try catalog.add(name: "Work", symbolName: "briefcase", color: .indigo, now: t0)
        XCTAssertThrowsError(try catalog.add(name: " work ", symbolName: "tray", color: .red, now: t0)) {
            XCTAssertEqual($0 as? TaskTreeError, .duplicateCategoryName)
        }
        XCTAssertThrowsError(try catalog.add(name: "  ", symbolName: "tray", color: .red, now: t0)) {
            XCTAssertEqual($0 as? TaskTreeError, .emptyTitle)
        }
        XCTAssertEqual(catalog.ordered.count, 1)
    }

    func test_catalog_renameAndReorder_renumbersSortIndex() throws {
        var catalog = CategoryCatalog(categories: [])
        let a = try catalog.add(name: "A", symbolName: "a.circle", color: .red, now: t0)
        let b = try catalog.add(name: "B", symbolName: "b.circle", color: .blue, now: t0)
        let c = try catalog.add(name: "C", symbolName: "c.circle", color: .green, now: t0)
        try catalog.rename(b.id, to: "Bee", now: t1)
        XCTAssertThrowsError(try catalog.rename(c.id, to: "bee", now: t1)) {
            XCTAssertEqual($0 as? TaskTreeError, .duplicateCategoryName)
        }
        try catalog.rename(b.id, to: "BEE", now: t1)            // same category, case change allowed
        try catalog.setSymbol(a.id, "star", now: t1)
        try catalog.setColor(a.id, .purple, now: t1)
        try catalog.move(c.id, to: 0, now: t2)
        XCTAssertEqual(catalog.ordered.map(\.name), ["C", "A", "BEE"])
        XCTAssertEqual(catalog.ordered.map(\.sortIndex), [0, 1, 2])
        XCTAssertEqual(catalog.ordered[1].symbolName, "star")
        XCTAssertEqual(catalog.ordered[1].color, .purple)
        let removed = try catalog.remove(a.id)
        XCTAssertEqual(removed.id, a.id)
        XCTAssertEqual(catalog.ordered.map(\.sortIndex), [0, 1])
        let missing = UUID()
        XCTAssertThrowsError(try catalog.remove(missing)) {
            XCTAssertEqual($0 as? TaskTreeError, .categoryNotFound(missing))
        }
    }

    func test_catalog_defaults_matchSpec() {
        let defaults = CategoryCatalog.defaults(now: t0)
        XCTAssertEqual(defaults.map(\.name), ["Personal", "Work", "Projects", "Learning", "Ideas"])
        XCTAssertEqual(defaults.map(\.symbolName), ["person", "briefcase", "folder", "book", "lightbulb"])
        XCTAssertEqual(defaults.map(\.color), [.blue, .indigo, .orange, .green, .yellow])
        XCTAssertEqual(defaults.map(\.sortIndex), [0, 1, 2, 3, 4])
        XCTAssertEqual(Set(defaults.map(\.id)).count, 5)
    }

    func test_defaults_useGivenNames() {
        let names = DefaultCategoryNames(personal: "Privat", work: "Arbeit", projects: "Projekte", learning: "Lernen",
                                         ideas: "Ideen")
        let defaults = CategoryCatalog.defaults(now: t0, names: names)
        XCTAssertEqual(defaults.map(\.name), ["Privat", "Arbeit", "Projekte", "Lernen", "Ideen"])
        XCTAssertEqual(defaults.map(\.symbolName), ["person", "briefcase", "folder", "book", "lightbulb"])
        XCTAssertEqual(DefaultCategoryNames.english.work, "Work")
    }
}
