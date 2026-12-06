import Foundation
import Observation
import OSLog
import TrellisDomain

private let logger = Logger(subsystem: "app.trellis", category: "DataTransfer")

enum ExportKind: CaseIterable, Sendable {
    case backup, markdown, csv

    /// "Trellis 2026-12-06.trellis-backup.json", ".md", ".csv".
    func fileName(date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let day = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        return "Trellis \(day).\(fileExtension)"
    }

    var fileExtension: String {
        switch self {
        case .backup: "trellis-backup.json"
        case .markdown: "md"
        case .csv: "csv"
        }
    }
}

enum ImportChoice: Sendable {
    case replace, add, cancel
}

/// What the import dialog shows before anything changes.
struct ImportSummary: Equatable, Sendable {
    let taskCount: Int
    let categoryCount: Int
    let exportedAt: Date
    /// Some of the backup's tasks are already in Trellis; adding makes copies.
    let overlaps: Bool
}

/// Save/open panels and alerts. `SystemFileDialogs` in the app; a fake in tests.
@MainActor
protocol FileDialogs: AnyObject {
    func saveURL(suggestedName: String) -> URL?
    func openURL() -> URL?
    func askImportChoice(_ summary: ImportSummary) -> ImportChoice
    func showError(_ message: String)
    func showInfo(_ message: String)
}

/// Export (backup, Markdown, CSV) and import of a backup (BC-DATA-1…3). Files go only where the user chooses,
/// plus the automatic pre-import backup in `backupsDirectory`.
@MainActor
@Observable
final class DataTransferModel {
    @ObservationIgnored let store: TaskStore
    @ObservationIgnored private let dialogs: FileDialogs
    /// Automatic "Before import …" backups. Never cleaned up automatically.
    let backupsDirectory: URL
    @ObservationIgnored private let appVersion: String
    @ObservationIgnored private let calendar: Calendar
    @ObservationIgnored private let locale: Locale

    init(store: TaskStore, dialogs: FileDialogs, backupsDirectory: URL, appVersion: String,
         calendar: Calendar = .autoupdatingCurrent, locale: Locale = .autoupdatingCurrent) {
        self.store = store
        self.dialogs = dialogs
        self.backupsDirectory = backupsDirectory
        self.appVersion = appVersion
        self.calendar = calendar
        self.locale = locale
    }

    /// Default location: ~/Library/Application Support/Trellis/Backups.
    static var defaultBackupsDirectory: URL {
        URL.applicationSupportDirectory.appendingPathComponent("Trellis/Backups", isDirectory: true)
    }

    var isAvailable: Bool { store.loadState == .ready }

    // MARK: - Export

    func export(_ kind: ExportKind) {
        guard isAvailable else { return dialogs.showError(Self.notReady) }
        let now = store.currentDate()
        guard let url = dialogs.saveURL(suggestedName: kind.fileName(date: now, calendar: calendar)) else { return }
        do {
            try data(for: kind, now: now).write(to: url, options: .atomic)
            logger.info("Exported \(self.store.tree.allTasks.count, privacy: .public) task(s)")
        } catch {
            dialogs.showError(String(localized: "Couldn't save the export. \(error.localizedDescription)"))
        }
    }

    private func data(for kind: ExportKind, now: Date) throws -> Data {
        switch kind {
        case .backup:
            return try BackupCodec.encode(currentDocument(now: now))
        case .markdown:
            return Data(MarkdownExporter.render(tree: store.tree, catalog: store.catalog, now: now,
                                                calendar: calendar, locale: locale).utf8)
        case .csv:
            return Data(CSVExporter.render(tree: store.tree, catalog: store.catalog).utf8)
        }
    }

    private func currentDocument(now: Date) -> BackupDocument {
        BackupDocument(appVersion: appVersion, exportedAt: now, tasks: store.tree.allTasks, categories: store.catalog.ordered)
    }

    // MARK: - Import

    /// Open a backup, show what's in it, then replace or add as the user chooses. Nothing changes on Cancel or on any
    /// error; Replace first saves the current data as an automatic backup.
    func importBackup() {
        guard isAvailable else { return dialogs.showError(Self.notReady) }
        guard let url = dialogs.openURL() else { return }
        let document: BackupDocument
        do {
            document = try BackupCodec.decode(Data(contentsOf: url))
        } catch BackupError.newerVersion {
            return dialogs.showError(String(localized: "This backup was made by a newer Trellis. Update Trellis to import it."))
        } catch {
            return dialogs.showError(String(localized: "This file isn't a Trellis backup Trellis can read."))
        }
        let summary = ImportSummary(taskCount: document.tasks.count, categoryCount: document.categories.count,
                                    exportedAt: document.exportedAt,
                                    overlaps: BackupMerge.overlaps(document, tree: store.tree))
        switch dialogs.askImportChoice(summary) {
        case .cancel:
            return
        case .add:
            guard store.addImported(document) else { return dialogs.showError(store.lastError ?? Self.notReady) }
            logger.info("Imported (add) \(document.tasks.count, privacy: .public) task(s)")
        case .replace:
            let saved: URL
            do {
                saved = try saveAutomaticBackup()
            } catch {
                return dialogs.showError(String(localized:
                    "Couldn't save a backup of your current tasks, so nothing was imported. \(error.localizedDescription)"))
            }
            let contents = BackupCodec.contents(of: document)
            guard store.replaceAll(tree: contents.tree, catalog: contents.catalog) else {
                return dialogs.showError(store.lastError ?? Self.notReady)
            }
            logger.info("Imported (replace) \(document.tasks.count, privacy: .public) task(s)")
            dialogs.showInfo(String(localized:
                "Your previous tasks were saved as \u{201C}\(saved.lastPathComponent)\u{201D} in the Backups folder. ⌘Z undoes the import."))
        }
    }

    private func saveAutomaticBackup() throws -> URL {
        let now = store.currentDate()
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now)
        let stamp = String(format: "%04d-%02d-%02d %02d.%02d.%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0,
                           parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0)
        try FileManager.default.createDirectory(at: backupsDirectory, withIntermediateDirectories: true)
        var url = backupsDirectory.appendingPathComponent("Before import \(stamp).\(ExportKind.backup.fileExtension)")
        var copy = 2
        while FileManager.default.fileExists(atPath: url.path) {
            url = backupsDirectory.appendingPathComponent("Before import \(stamp) \(copy).\(ExportKind.backup.fileExtension)")
            copy += 1
        }
        try BackupCodec.encode(currentDocument(now: now)).write(to: url, options: .withoutOverwriting)
        return url
    }

    private static let notReady = String(localized: "Trellis is still loading your tasks. Try again in a moment.")
}
