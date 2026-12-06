import XCTest
import TrellisDomain
@testable import Trellis

/// Export and import through the app (BC-DATA-1…3).
@MainActor
final class DataTransferModelTests: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("DataTransfer-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private var backupsDirectory: URL { directory.appendingPathComponent("Backups") }

    private func makeModel(_ fixture: StoreFixture, _ dialogs: FakeFileDialogs, backups: URL? = nil,
                           calendar: Calendar.Identifier = .gregorian, maxFileSize: Int = 200_000_000) -> DataTransferModel {
        var calendar = Calendar(identifier: calendar)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return DataTransferModel(store: fixture.store, dialogs: dialogs, backupsDirectory: backups ?? backupsDirectory,
                                 appVersion: "0.2.0", calendar: calendar, maxFileSize: maxFileSize)
    }

    /// Writes a backup file of `titles` (category "Garden") and returns its URL.
    private func backupFile(_ titles: [String], ids: [UUID]? = nil) throws -> URL {
        let t = Date(timeIntervalSince1970: 1_700_000_000)
        let garden = TrellisDomain.Category(name: "Garden", symbolName: "leaf", color: .green, createdAt: t, updatedAt: t)
        let tasks = titles.enumerated().map { index, title in
            TaskItem(id: ids?[index] ?? UUID(), title: title, categoryID: garden.id, sortIndex: index, createdAt: t, updatedAt: t)
        }
        let url = directory.appendingPathComponent("in-\(UUID().uuidString).trellis-backup.json")
        let doc = BackupDocument(appVersion: "0.2.0", exportedAt: t, tasks: tasks, categories: [garden])
        try BackupCodec.encode(doc).write(to: url)
        return url
    }

    // MARK: Export

    func test_exportBackup_writesDecodableFileWithAllTasks() async throws {
        let fixture = await StoreFixture()
        let parent = await fixture.add("Parent")
        await fixture.add("Child", under: parent)
        let dialogs = FakeFileDialogs()
        dialogs.saveResult = directory.appendingPathComponent("out.trellis-backup.json")
        makeModel(fixture, dialogs).export(.backup)
        XCTAssertEqual(dialogs.suggestedNames, ["Trellis 2027-01-15.trellis-backup.json"])
        let doc = try BackupCodec.decode(Data(contentsOf: try XCTUnwrap(dialogs.saveResult)))
        XCTAssertEqual(Set(doc.tasks), Set(fixture.store.tree.allTasks))
        XCTAssertEqual(doc.categories.count, fixture.store.catalog.ordered.count)
        XCTAssertEqual(doc.appVersion, "0.2.0")
        XCTAssertTrue(dialogs.errors.isEmpty)
    }

    func test_exportMarkdownAndCSV_writeFiles() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Water plants")
        let dialogs = FakeFileDialogs()
        let model = makeModel(fixture, dialogs)
        dialogs.saveResult = directory.appendingPathComponent("out.md")
        model.export(.markdown)
        dialogs.saveResult = directory.appendingPathComponent("out.csv")
        model.export(.csv)
        XCTAssertEqual(dialogs.suggestedNames, ["Trellis 2027-01-15.md", "Trellis 2027-01-15.csv"])
        XCTAssertTrue(try String(contentsOf: directory.appendingPathComponent("out.md"), encoding: .utf8).contains("- [ ] Water plants"))
        let csv = try Data(contentsOf: directory.appendingPathComponent("out.csv"))
        XCTAssertEqual(Array(csv.prefix(3)), [0xEF, 0xBB, 0xBF], "UTF-8 byte order mark for Excel")
        XCTAssertTrue(String(decoding: csv.dropFirst(3), as: UTF8.self).hasPrefix(CSVExporter.header))
    }

    func test_export_cancelledPanel_writesNothing() async throws {
        let fixture = await StoreFixture()
        let dialogs = FakeFileDialogs()
        makeModel(fixture, dialogs).export(.csv)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: directory.path).isEmpty)
        XCTAssertTrue(dialogs.errors.isEmpty)
    }

    func test_export_writeFailure_showsError() async {
        let fixture = await StoreFixture()
        let dialogs = FakeFileDialogs()
        dialogs.saveResult = directory.appendingPathComponent("missing/folder/out.md")
        makeModel(fixture, dialogs).export(.markdown)
        XCTAssertEqual(dialogs.errors.count, 1)
        XCTAssertTrue(dialogs.errors[0].hasPrefix("Couldn't save the export."))
    }

    // MARK: Import

    func test_import_replace_writesAutomaticBackupFirst_thenReplaces() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Current task")
        let dialogs = FakeFileDialogs()
        dialogs.openResult = try backupFile(["From backup"])
        dialogs.choice = .replace
        await makeModel(fixture, dialogs).importBackup()
        await fixture.store.persistenceIdle()

        XCTAssertEqual(dialogs.summaries.first, ImportSummary(taskCount: 1, categoryCount: 1,
                                                             exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
                                                             overlaps: false))
        let saved = try FileManager.default.contentsOfDirectory(at: backupsDirectory, includingPropertiesForKeys: nil)
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved[0].lastPathComponent, "Before import 2027-01-15 08.00.00.trellis-backup.json")
        XCTAssertEqual(try BackupCodec.decode(Data(contentsOf: saved[0])).tasks.map(\.title), ["Current task"])
        XCTAssertEqual(fixture.repository.storedTasks.map(\.title), ["From backup"])
        XCTAssertEqual(dialogs.infos.count, 1)
        XCTAssertTrue(dialogs.infos[0].contains("Before import 2027-01-15 08.00.00.trellis-backup.json"))
    }

    func test_import_add_appends_noAutomaticBackup() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Current task")
        let dialogs = FakeFileDialogs()
        dialogs.openResult = try backupFile(["Imported"])
        dialogs.choice = .add
        await makeModel(fixture, dialogs).importBackup()
        await fixture.store.persistenceIdle()
        XCTAssertEqual(Set(fixture.repository.storedTasks.map(\.title)), ["Current task", "Imported"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: backupsDirectory.path))
    }

    func test_import_cancel_changesNothing() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Current task")
        let dialogs = FakeFileDialogs()
        dialogs.openResult = try backupFile(["Imported"])
        await makeModel(fixture, dialogs).importBackup()
        await fixture.store.persistenceIdle()
        XCTAssertEqual(fixture.repository.storedTasks.map(\.title), ["Current task"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: backupsDirectory.path))
    }

    func test_import_overlappingBackup_summaryWarns() async throws {
        let fixture = await StoreFixture()
        let existing = await fixture.add("Same task")
        let dialogs = FakeFileDialogs()
        dialogs.openResult = try backupFile(["Same task"], ids: [existing])
        await makeModel(fixture, dialogs).importBackup()
        XCTAssertEqual(dialogs.summaries.first?.overlaps, true)
    }

    func test_import_unreadableOrNewer_showsMessage_changesNothing() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Current task")
        let dialogs = FakeFileDialogs()
        let model = makeModel(fixture, dialogs)
        let junk = directory.appendingPathComponent("junk.json")
        try Data("hello".utf8).write(to: junk)
        dialogs.openResult = junk
        await model.importBackup()
        let newer = directory.appendingPathComponent("newer.json")
        try Data(#"{"format":"app.trellis.backup","formatVersion":99}"#.utf8).write(to: newer)
        dialogs.openResult = newer
        await model.importBackup()
        XCTAssertEqual(dialogs.errors, [
            "This file isn't a Trellis backup Trellis can read.",
            "This backup was made by a newer Trellis. Update Trellis to import it.",
        ])
        XCTAssertTrue(dialogs.summaries.isEmpty)
        await fixture.store.persistenceIdle()
        XCTAssertEqual(fixture.repository.storedTasks.map(\.title), ["Current task"])
    }

    func test_import_replace_backupWriteFails_aborts() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Current task")
        let blocker = directory.appendingPathComponent("file-not-folder")
        try Data().write(to: blocker)
        let dialogs = FakeFileDialogs()
        dialogs.openResult = try backupFile(["From backup"])
        dialogs.choice = .replace
        await makeModel(fixture, dialogs, backups: blocker.appendingPathComponent("Backups")).importBackup()
        await fixture.store.persistenceIdle()
        XCTAssertEqual(dialogs.errors.count, 1)
        XCTAssertTrue(dialogs.errors[0].hasPrefix("Couldn't save a backup of your current tasks, so nothing was imported."))
        XCTAssertEqual(fixture.repository.storedTasks.map(\.title), ["Current task"])
    }

    // MARK: Review fixes

    func test_fileNames_useGregorianDatesWhateverTheUserCalendar() async throws {
        let fixture = await StoreFixture()
        let dialogs = FakeFileDialogs()
        makeModel(fixture, dialogs, calendar: .buddhist).export(.csv)
        XCTAssertEqual(dialogs.suggestedNames, ["Trellis 2027-01-15.csv"])
    }

    func test_import_writeFails_reportsFailureNotSuccess() async throws {
        let fixture = await StoreFixture()
        await fixture.add("Current task")
        await fixture.store.persistenceIdle()
        let dialogs = FakeFileDialogs()
        dialogs.openResult = try backupFile(["From backup"])
        dialogs.choice = .replace
        fixture.repository.failNextApply = true
        await makeModel(fixture, dialogs).importBackup()
        XCTAssertTrue(dialogs.infos.isEmpty, "no success message for an import that wasn't saved")
        XCTAssertEqual(dialogs.errors.count, 1)
        XCTAssertTrue(dialogs.errors[0].hasPrefix("Couldn't save the imported tasks."))
        XCTAssertEqual(fixture.repository.storedTasks.map(\.title), ["Current task"])
    }

    func test_import_successMessage_saysWhereToUndo() async throws {
        let fixture = await StoreFixture()
        let dialogs = FakeFileDialogs()
        dialogs.openResult = try backupFile(["From backup"])
        dialogs.choice = .replace
        await makeModel(fixture, dialogs).importBackup()
        XCTAssertTrue(dialogs.infos.first?.contains("press ⌘Z in the Trellis popover") == true)
    }

    func test_import_tooLargeFile_isRefusedWithoutReading() async throws {
        let fixture = await StoreFixture()
        let dialogs = FakeFileDialogs()
        dialogs.openResult = try backupFile(["A", "B", "C"])
        await makeModel(fixture, dialogs, maxFileSize: 100).importBackup()
        XCTAssertEqual(dialogs.errors, ["This file is too large to be a Trellis backup."])
        XCTAssertTrue(dialogs.summaries.isEmpty)
    }
}
