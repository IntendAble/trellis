import XCTest
@testable import TrellisDomain

final class BackupTests: XCTestCase {
    private func sampleDocument() throws -> BackupDocument {
        let work = Category(name: "Work", symbolName: "briefcase", color: .indigo, sortIndex: 0, createdAt: t0, updatedAt: t1)
        let garden = Category(name: "Garden", symbolName: "leaf", color: .green, sortIndex: 1, createdAt: t0, updatedAt: t0)
        let root = TaskItem(title: "Launch", notes: "Line one\nLine two", priority: .urgent, categoryID: work.id,
                            sortIndex: 0, pinnedAt: t1, due: .moment(t2), createdAt: t0, updatedAt: t1)
        let child = TaskItem(parentID: root.id, title: "Copy", isCompleted: true, completedAt: t1, priority: .low,
                             sortIndex: 0, hiddenAt: t2, due: .day(year: 2026, month: 12, day: 5), createdAt: t0, updatedAt: t2)
        let other = TaskItem(title: "Other", priority: .medium, categoryID: garden.id, sortIndex: 1, createdAt: t1, updatedAt: t1)
        let high = TaskItem(parentID: root.id, title: "High", priority: .high, sortIndex: 1, createdAt: t0, updatedAt: t0)
        let plain = TaskItem(parentID: root.id, title: "Plain", sortIndex: 2, createdAt: t0, updatedAt: t0)
        return BackupDocument(appVersion: "0.2.0", exportedAt: t2, tasks: [root, child, other, high, plain],
                              categories: [work, garden])
    }

    private func json(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: Codec

    func test_roundTrip_keepsEveryField() throws {
        let doc = try sampleDocument()
        let decoded = try BackupCodec.decode(try BackupCodec.encode(doc))
        XCTAssertEqual(decoded.appVersion, doc.appVersion)
        XCTAssertEqual(decoded.exportedAt, doc.exportedAt)
        XCTAssertEqual(Set(decoded.tasks), Set(doc.tasks))
        XCTAssertEqual(Set(decoded.categories), Set(doc.categories))
    }

    func test_encode_writesFormatAndVersion() throws {
        let object = try json(try BackupCodec.encode(try sampleDocument()))
        XCTAssertEqual(object["format"] as? String, "app.trellis.backup")
        XCTAssertEqual(object["formatVersion"] as? Int, 1)
        let tasks = try XCTUnwrap(object["tasks"] as? [[String: Any]])
        let dues = tasks.compactMap { $0["due"] as? [String: Any] }
        XCTAssertTrue(dues.contains { ($0["day"] as? String) == "2026-12-05" })
        XCTAssertTrue(dues.contains { ($0["at"] as? String)?.hasSuffix("Z") == true })
    }

    func test_decode_wrongFormat_isUnreadable() throws {
        var object = try json(try BackupCodec.encode(try sampleDocument()))
        object["format"] = "something.else"
        let data = try JSONSerialization.data(withJSONObject: object)
        XCTAssertThrowsError(try BackupCodec.decode(data)) { XCTAssertEqual($0 as? BackupError, .unreadable) }
    }

    func test_decode_notJSON_isUnreadable() {
        XCTAssertThrowsError(try BackupCodec.decode(Data("not json".utf8))) { XCTAssertEqual($0 as? BackupError, .unreadable) }
    }

    func test_decode_duplicateTaskIDs_isUnreadable() throws {
        var doc = try sampleDocument()
        doc.tasks.append(doc.tasks[0])
        let data = try BackupCodec.encode(doc)
        XCTAssertThrowsError(try BackupCodec.decode(data)) { XCTAssertEqual($0 as? BackupError, .unreadable) }
    }

    func test_decode_newerVersion_isRefused() throws {
        var object = try json(try BackupCodec.encode(try sampleDocument()))
        object["formatVersion"] = 2
        let data = try JSONSerialization.data(withJSONObject: object)
        XCTAssertThrowsError(try BackupCodec.decode(data)) { XCTAssertEqual($0 as? BackupError, .newerVersion) }
    }

    func test_contents_repairsBrokenStructureWithoutDroppingRecords() throws {
        let a = UUID(), b = UUID()
        let tasks = [
            TaskItem(id: a, parentID: b, title: "A", createdAt: t0, updatedAt: t0),
            TaskItem(id: b, parentID: a, title: "B", createdAt: t1, updatedAt: t1),          // cycle
            TaskItem(parentID: UUID(), title: "Orphan", categoryID: UUID(), createdAt: t0, updatedAt: t0),
        ]
        let contents = BackupCodec.contents(of: BackupDocument(appVersion: "0.2.0", exportedAt: t2, tasks: tasks, categories: []))
        XCTAssertEqual(contents.tree.allTasks.count, 3)
        XCTAssertFalse(contents.repair.isEmpty)
        XCTAssertTrue(contents.tree.allTasks.allSatisfy { $0.categoryID == nil })
    }

    // MARK: Merge

    func test_adding_givesNewIDs_appendsAfterRoots_keepsHierarchyAndState() throws {
        var current = TaskTree(tasks: [])
        try current.add("Existing")
        let doc = try sampleDocument()
        let merged = BackupMerge.adding(doc, to: current, catalog: CategoryCatalog(categories: []), now: t2)
        XCTAssertEqual(merged.tree.children(of: nil).map(\.title), ["Existing", "Launch", "Other"])
        let launch = try XCTUnwrap(merged.tree.children(of: nil).first { $0.title == "Launch" })
        let copy = try XCTUnwrap(merged.tree.children(of: launch.id).first)
        XCTAssertEqual(copy.title, "Copy")
        XCTAssertTrue(copy.isCompleted)
        XCTAssertNotNil(copy.hiddenAt)
        XCTAssertEqual(copy.due, .day(year: 2026, month: 12, day: 5))
        XCTAssertEqual(launch.notes, "Line one\nLine two")
        XCTAssertNotNil(launch.pinnedAt)
        let importedIDs = Set(doc.tasks.map(\.id))
        XCTAssertTrue(merged.tree.allTasks.allSatisfy { !importedIDs.contains($0.id) })
    }

    func test_adding_mergesCategoryByNameIgnoringCase_andAddsNewOnesLast() throws {
        let existingWork = Category(name: "WORK", symbolName: "star", color: .red, sortIndex: 0, createdAt: t0, updatedAt: t0)
        let catalog = CategoryCatalog(categories: [existingWork])
        let doc = try sampleDocument()
        let merged = BackupMerge.adding(doc, to: TaskTree(tasks: []), catalog: catalog, now: t2)
        XCTAssertEqual(merged.catalog.ordered.map(\.name), ["WORK", "Garden"])
        XCTAssertEqual(merged.catalog.ordered.first?.id, existingWork.id)
        XCTAssertEqual(merged.catalog.ordered.first?.color, .red)
        let garden = try XCTUnwrap(merged.catalog.ordered.last)
        XCTAssertFalse(doc.categories.map(\.id).contains(garden.id))
        let launch = try XCTUnwrap(merged.tree.allTasks.first { $0.title == "Launch" })
        let other = try XCTUnwrap(merged.tree.allTasks.first { $0.title == "Other" })
        XCTAssertEqual(launch.categoryID, existingWork.id)
        XCTAssertEqual(other.categoryID, garden.id)
    }

    func test_overlaps_trueWhenBackupTaskIDsAlreadyPresent() throws {
        let doc = try sampleDocument()
        XCTAssertFalse(BackupMerge.overlaps(doc, tree: TaskTree(tasks: [])))
        XCTAssertTrue(BackupMerge.overlaps(doc, tree: TaskTree(tasks: [doc.tasks[2]])))
    }

    // MARK: Review fixes

    func test_adding_extremeOrNegativeSortIndexes_rootsFollowCurrentInBackupOrder() throws {
        var current = TaskTree(tasks: [])
        try current.add("Existing")
        let tasks = [
            TaskItem(title: "Huge", sortIndex: Int.max, createdAt: t0, updatedAt: t0),
            TaskItem(title: "Negative", sortIndex: -5, createdAt: t0, updatedAt: t0),
        ]
        let doc = BackupDocument(appVersion: "0.2.0", exportedAt: t2, tasks: tasks, categories: [])
        let merged = BackupMerge.adding(doc, to: current, catalog: CategoryCatalog(categories: []), now: t2)
        XCTAssertEqual(merged.tree.children(of: nil).map(\.title), ["Existing", "Negative", "Huge"])
    }

    func test_adding_taskWhoseParentIsNotInBackup_goesAfterImportedRoots() throws {
        let tasks = [
            TaskItem(parentID: UUID(), title: "Stray", sortIndex: 0, createdAt: t0, updatedAt: t0),
            TaskItem(title: "Root A", sortIndex: 0, createdAt: t0, updatedAt: t0),
            TaskItem(title: "Root B", sortIndex: 1, createdAt: t0, updatedAt: t0),
        ]
        let doc = BackupDocument(appVersion: "0.2.0", exportedAt: t2, tasks: tasks, categories: [])
        let merged = BackupMerge.adding(doc, to: TaskTree(tasks: []), catalog: CategoryCatalog(categories: []), now: t2)
        XCTAssertEqual(merged.tree.children(of: nil).map(\.title), ["Root A", "Root B", "Stray"])
    }

    func test_decode_normalizesNames_mergesClashingCategories_namesUntitledTasks() throws {
        let work = Category(name: "Work", symbolName: "briefcase", color: .indigo, sortIndex: 0, createdAt: t0, updatedAt: t0)
        let clash = Category(name: "  work ", symbolName: "star", color: .red, sortIndex: 1, createdAt: t0, updatedAt: t0)
        let blank = Category(name: "   ", symbolName: "tag", color: .gray, sortIndex: 2, createdAt: t0, updatedAt: t0)
        let tasks = [
            TaskItem(title: "  Spaced   title ", categoryID: clash.id, createdAt: t0, updatedAt: t0),
            TaskItem(title: "   ", sortIndex: 1, createdAt: t0, updatedAt: t0),
        ]
        let data = try BackupCodec.encode(BackupDocument(appVersion: "0.2.0", exportedAt: t2, tasks: tasks,
                                                         categories: [work, clash, blank]))
        let doc = try BackupCodec.decode(data)
        XCTAssertEqual(doc.categories.map(\.name), ["Work", "Category"])
        XCTAssertEqual(doc.tasks.map(\.title), ["Spaced title", "Untitled task"])
        XCTAssertEqual(doc.tasks[0].categoryID, work.id)
    }

    func test_decode_usesGivenFallbacks() throws {
        let blank = Category(name: " ", symbolName: "tag", color: .gray, createdAt: t0, updatedAt: t0)
        let tasks = [TaskItem(title: "  ", createdAt: t0, updatedAt: t0)]
        let data = try BackupCodec.encode(BackupDocument(appVersion: "0.2.0", exportedAt: t2, tasks: tasks,
                                                         categories: [blank]))
        let doc = try BackupCodec.decode(data, fallbacks: BackupFallbacks(untitledTask: "Unbenannte Aufgabe",
                                                                         category: "Kategorie"))
        XCTAssertEqual(doc.categories.map(\.name), ["Kategorie"])
        XCTAssertEqual(doc.tasks.map(\.title), ["Unbenannte Aufgabe"])
    }

    func test_adding_matchesCategoryNamesLikeTheCatalog() throws {
        let existing = Category(name: "Straße", symbolName: "car", color: .blue, createdAt: t0, updatedAt: t0)
        let imported = Category(name: "STRASSE", symbolName: "car", color: .red, createdAt: t0, updatedAt: t0)
        let doc = BackupDocument(appVersion: "0.2.0", exportedAt: t2, tasks: [], categories: [imported])
        let merged = BackupMerge.adding(doc, to: TaskTree(tasks: []), catalog: CategoryCatalog(categories: [existing]), now: t2)
        XCTAssertEqual(merged.catalog.ordered.count,
                       "Straße".compare("STRASSE", options: .caseInsensitive) == .orderedSame ? 1 : 2,
                       "follows the catalog's own case-insensitive rule")
    }

    // MARK: Settings

    func test_settings_roundTrip() throws {
        var doc = try sampleDocument()
        doc.settings = ["appearance": .string("dark"), "remindersEnabled": .bool(false),
                        "reminderOffsets": .ints([1440, 5, -1]), "reminderDateOnlyMinutes": .int(540)]
        let decoded = try BackupCodec.decode(try BackupCodec.encode(doc))
        XCTAssertEqual(decoded.settings, doc.settings)
    }

    func test_settings_absent_decodesNil_andIsNotWritten() throws {
        let data = try BackupCodec.encode(try sampleDocument())
        XCTAssertNil(try json(data)["settings"])
        XCTAssertNil(try BackupCodec.decode(data).settings)
    }

    func test_settings_unknownShapes_areIgnored() throws {
        var object = try json(try BackupCodec.encode(try sampleDocument()))
        object["settings"] = ["nested": ["x": 1], "list": ["a"], "flag": true, "name": "dark", "number": 3]
        let decoded = try BackupCodec.decode(try JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(decoded.settings, ["flag": .bool(true), "name": .string("dark"), "number": .int(3)])
    }
}
