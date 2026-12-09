import XCTest
@testable import TrellisDomain

final class ExporterTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/London")!
        return calendar
    }

    private let locale = Locale(identifier: "en_GB")

    /// 2026-12-06 10:00 London.
    private var now: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 6, hour: 10))! }

    private func sample() throws -> (TaskTree, CategoryCatalog) {
        let work = Category(name: "Work", symbolName: "briefcase", color: .indigo, createdAt: t0, updatedAt: t0)
        let catalog = CategoryCatalog(categories: [work])
        var tree = TaskTree(tasks: [])
        let launch = try tree.add("Launch website", category: work.id)
        let copy = try tree.add("Write copy", under: launch)
        let photos = try tree.add("Pick photos", under: copy)
        try tree.add("Plan weekend")
        let dueAt = calendar.date(from: DateComponents(year: 2026, month: 12, day: 8, hour: 17))!
        try tree.setPriority(launch, .urgent, now: t0)
        try tree.setDue(launch, .moment(dueAt), now: t0, calendar: calendar)
        try tree.setPinned(launch, true, now: t0)
        try tree.setCompleted(copy, true, now: t0)
        try tree.setDue(photos, .day(year: 2026, month: 12, day: 5), now: t0, calendar: calendar)
        try tree.setNotes(photos, "Ask Dana.\nSecond line", now: t0)
        try tree.setHidden(photos, true, now: t0)
        return (tree, catalog)
    }

    func test_markdown_nestedChecklistWithAttributesAndNotes() throws {
        let (tree, catalog) = try sample()
        let text = MarkdownExporter.render(tree: tree, catalog: catalog, now: now, calendar: calendar, locale: locale)
        XCTAssertEqual(text, """
        # Trellis — 6 Dec 2026

        - [ ] Launch website · ‼ · Work · due 8 Dec 2026 17:00 · pinned
          - [x] Write copy
            - [ ] Pick photos · due 5 Dec 2026 · hidden
              > Ask Dana.
              > Second line
        - [ ] Plan weekend

        """)
    }

    func test_markdown_usesGivenLabels_andLocaleDateTemplate() throws {
        let (tree, catalog) = try sample()
        let labels = MarkdownLabels(heading: { "Trellis – Stand \($0)" }, due: { "fällig \($0)" },
                                    pinned: "angeheftet", hidden: "ausgeblendet")
        let text = MarkdownExporter.render(tree: tree, catalog: catalog, now: now, calendar: calendar,
                                           locale: Locale(identifier: "de_DE"), labels: labels)
        let lines = text.components(separatedBy: "\n")
        XCTAssertTrue(lines[0].hasPrefix("# Trellis – Stand 6. Dez"), lines[0])
        XCTAssertTrue(lines[2].contains("· fällig 8. Dez. 2026 17:00 · angeheftet"), lines[2])
        XCTAssertTrue(lines[4].contains("· fällig 5. Dez. 2026 · ausgeblendet"), lines[4])
        XCTAssertFalse(text.contains("pinned") || text.contains("hidden") || text.contains("due "), text)
    }

    func test_markdown_emptyTree_hasHeadingOnly() {
        let text = MarkdownExporter.render(tree: TaskTree(tasks: []), catalog: CategoryCatalog(categories: []),
                                           now: now, calendar: calendar, locale: locale)
        XCTAssertEqual(text, "# Trellis — 6 Dec 2026\n")
    }

    func test_csv_headerAndRowsInTreeOrder() throws {
        let (tree, catalog) = try sample()
        let text = CSVExporter.render(tree: tree, catalog: catalog)
        XCTAssertTrue(text.hasPrefix("\u{FEFF}"), "BOM so Excel reads UTF-8")
        let lines = String(text.dropFirst()).components(separatedBy: "\r\n")
        XCTAssertEqual(lines.first, "Title,Path,Level,Completed,Completed at,Priority,Category,Due,Notes,Pinned,Hidden,Created,Updated")
        XCTAssertEqual(CSVExporter.header, lines.first)
        XCTAssertTrue(lines[1].hasPrefix("Launch website,,1,no,,urgent,Work,2026-12-08T17:00:00Z,,yes,no,"))
        XCTAssertTrue(lines[2].hasPrefix("Write copy,Launch website,2,yes,2027-01-15T08:00:00Z,none,,,,no,no,"))
        XCTAssertTrue(lines[3].hasPrefix("Pick photos,Launch website › Write copy,3,no,,none,,2026-12-05,\"Ask Dana.\nSecond line\",no,yes,"))
        XCTAssertTrue(text.contains("Plan weekend,,1,no,,none,,,,no,no,"))
        XCTAssertTrue(text.hasSuffix("\r\n"))
    }

    func test_csv_quotesCommasQuotesAndNewlines() throws {
        var tree = TaskTree(tasks: [])
        let id = try tree.add("Say \"hi\", then go")
        try tree.setNotes(id, "a,b", now: t0)
        let text = CSVExporter.render(tree: tree, catalog: CategoryCatalog(categories: []))
        XCTAssertTrue(text.contains("\"Say \"\"hi\"\", then go\",,1,no,,none,,,\"a,b\",no,no,"))
    }

    func test_csv_neutralizesSpreadsheetFormulas() throws {
        var tree = TaskTree(tasks: [])
        let id = try tree.add("=HYPERLINK(\"x\")")
        try tree.setNotes(id, "+1", now: t0)
        try tree.add("@sum")
        try tree.add("-5 degrees")
        let text = CSVExporter.render(tree: tree, catalog: CategoryCatalog(categories: []))
        XCTAssertTrue(text.contains("\"'=HYPERLINK(\"\"x\"\")\""))
        XCTAssertTrue(text.contains(",'+1,"))
        XCTAssertTrue(text.contains("\r\n'@sum,"))
        XCTAssertTrue(text.contains("\r\n'-5 degrees,"))
    }

    func test_markdown_windowsLineEndsAndInlineMarkup() throws {
        var tree = TaskTree(tasks: [])
        let id = try tree.add("Fix *all* the [links]_now_")
        try tree.setNotes(id, "one\r\ntwo", now: t0)
        let text = MarkdownExporter.render(tree: tree, catalog: CategoryCatalog(categories: []), now: now,
                                           calendar: calendar, locale: locale)
        XCTAssertTrue(text.contains("- [ ] Fix \\*all\\* the \\[links\\]\\_now\\_\n"))
        XCTAssertTrue(text.contains("  > one\n  > two\n"))
        XCTAssertFalse(text.contains("  > \n"))
    }
}
