import Foundation
import Observation
import OSLog
import TrellisDomain

private let logger = Logger(subsystem: "app.trellis", category: "DataTransfer")

enum ExportKind: CaseIterable, Sendable {
    case backup, markdown, csv

    /// "Trellis 2026-12-06.trellis-backup.json", ".md", ".csv" — Gregorian whatever the user's calendar, in its time zone.
    func fileName(date: Date, calendar: Calendar) -> String {
        let parts = calendar.gregorianInSameZone.dateComponents([.year, .month, .day], from: date)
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

extension Calendar {
    /// File names and stamps are always Gregorian (yyyy-MM-dd), in this calendar's time zone.
    var gregorianInSameZone: Calendar {
        var gregorian = Calendar(identifier: .gregorian)
        gregorian.timeZone = timeZone
        return gregorian
    }
}

enum ImportChoice: Sendable {
    case replace, add, cancel
}

/// The import dialog's answer: what to do with the tasks, and whether to restore the backup's settings too.
struct ImportDecision: Equatable, Sendable {
    var choice: ImportChoice
    var restoreSettings = false
}

/// What the import dialog shows before anything changes.
struct ImportSummary: Equatable, Sendable {
    let taskCount: Int
    let categoryCount: Int
    let exportedAt: Date
    /// Some of the backup's tasks are already in Trellis; adding makes copies.
    let overlaps: Bool
    /// The backup carries settings; the dialog then offers to restore them.
    var hasSettings = false
}

/// Save/open panels and alerts. `SystemFileDialogs` in the app; a fake in tests.
@MainActor
protocol FileDialogs: AnyObject {
    func saveURL(suggestedName: String) -> URL?
    func openURL() -> URL?
    func askImportChoice(_ summary: ImportSummary) -> ImportDecision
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
    /// Larger files are refused before reading (a real backup of thousands of tasks is a few MB).
    @ObservationIgnored private let maxFileSize: Int
    /// Called after settings were restored from a backup (the app re-applies Appearance).
    @ObservationIgnored var onSettingsRestored: (@MainActor () -> Void)?

    init(store: TaskStore, dialogs: FileDialogs, backupsDirectory: URL, appVersion: String,
         calendar: Calendar = .autoupdatingCurrent, locale: Locale = AppLanguage.locale, maxFileSize: Int = 200_000_000) {
        self.maxFileSize = maxFileSize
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
                                                calendar: calendar, locale: locale,
                                                labels: AppLanguage.markdownLabels).utf8)
        case .csv:
            return Data(CSVExporter.render(tree: store.tree, catalog: store.catalog).utf8)
        }
    }

    private func currentDocument(now: Date) -> BackupDocument {
        BackupDocument(appVersion: appVersion, exportedAt: now, tasks: store.tree.allTasks, categories: store.catalog.ordered,
                       settings: BackupSettings.capture(store.defaults))
    }

    // MARK: - Import

    /// Open a backup, show what's in it, then replace or add as the user chooses. Nothing changes on Cancel or on any
    /// error; Replace first saves the current data as an automatic backup. Reading, checking and merging run off the
    /// main thread; the result is reported only after it has been saved.
    func importBackup() async {
        guard isAvailable else { return dialogs.showError(Self.notReady) }
        guard let url = dialogs.openURL() else { return }
        let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        guard size <= maxFileSize else {
            return dialogs.showError(String(localized: "This file is too large to be a Trellis backup."))
        }
        let fallbacks = AppLanguage.backupFallbacks
        let read = await Task.detached(priority: .userInitiated) { () -> Result<BackupDocument, BackupError> in
            guard let data = try? Data(contentsOf: url) else { return .failure(.unreadable) }
            do { return .success(try BackupCodec.decode(data, fallbacks: fallbacks)) } catch let error as BackupError {
                return .failure(error)
            } catch {
                return .failure(.unreadable)
            }
        }.value
        let document: BackupDocument
        switch read {
        case .success(let decoded):
            document = decoded
        case .failure(.newerVersion):
            return dialogs.showError(String(localized: "This backup was made by a newer Trellis. Update Trellis to import it."))
        case .failure:
            return dialogs.showError(String(localized: "This file isn't a Trellis backup Trellis can read."))
        }
        let summary = ImportSummary(taskCount: document.tasks.count, categoryCount: document.categories.count,
                                    exportedAt: document.exportedAt,
                                    overlaps: BackupMerge.overlaps(document, tree: store.tree),
                                    hasSettings: !(document.settings ?? [:]).isEmpty)
        let decision = dialogs.askImportChoice(summary)
        let choice = decision.choice
        guard choice != .cancel else { return }

        var savedBackup: URL?
        if choice == .replace {
            do {
                savedBackup = try saveAutomaticBackup()
            } catch {
                return dialogs.showError(String(localized:
                    "Couldn't save a backup of your current tasks, so nothing was imported. \(error.localizedDescription)"))
            }
        }
        // Build the new contents off the main thread (repair and merge are linear but can be large).
        let base = (tree: store.tree, catalog: store.catalog)
        let now = store.currentDate()
        let target = await Task.detached(priority: .userInitiated) { () -> (tree: TaskTree, catalog: CategoryCatalog) in
            if choice == .replace {
                let contents = BackupCodec.contents(of: document)
                return (contents.tree, contents.catalog)
            }
            return BackupMerge.adding(document, to: base.tree, catalog: base.catalog, now: now)
        }.value
        // Add is computed against the data as it was; if anything changed meanwhile, merge again on the current data.
        let accepted: Bool
        if choice == .add, store.tree != base.tree || store.catalog != base.catalog {
            accepted = store.addImported(document)
        } else {
            accepted = store.replaceAll(tree: target.tree, catalog: target.catalog)
        }
        guard accepted else { return dialogs.showError(store.lastError ?? Self.notReady) }

        let failuresBefore = store.writeFailures
        await store.persistenceIdle()
        guard store.writeFailures == failuresBefore else {
            return dialogs.showError(String(localized:
                "Couldn't save the imported tasks. Trellis reloaded your saved tasks; nothing was imported."))
        }
        logger.info("Imported \(document.tasks.count, privacy: .public) task(s)")
        // Settings only once the tasks are safely saved, so a failed import changes nothing.
        var settingsNote = ""
        if decision.restoreSettings, let settings = document.settings, !settings.isEmpty {
            let applied = BackupSettings.apply(settings, to: store.defaults)
            logger.info("Restored \(applied, privacy: .public) setting(s)")
            onSettingsRestored?()
            settingsNote = " " + String(localized: "Your settings were restored from the backup; ⌘Z doesn't undo them.")
        }
        let undo = String(localized: "To undo the import, press ⌘Z in the Trellis popover.")
        if let savedBackup {
            dialogs.showInfo(String(localized:
                "Your previous tasks were saved as \u{201C}\(savedBackup.lastPathComponent)\u{201D} in the Backups folder.") + " " + undo + settingsNote)
        } else {
            dialogs.showInfo(String(localized: "Added \(document.tasks.count) tasks.", comment: "After adding a backup's tasks") + " " + undo + settingsNote)
        }
    }

    private func saveAutomaticBackup() throws -> URL {
        let now = store.currentDate()
        let parts = calendar.gregorianInSameZone.dateComponents([.year, .month, .day, .hour, .minute, .second], from: now)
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
