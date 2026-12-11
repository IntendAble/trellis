import AppKit
import UniformTypeIdentifiers

/// AppKit panels and alerts for export and import. Trellis is an accessory app, so it comes to the front first.
@MainActor
final class SystemFileDialogs: FileDialogs {
    func saveURL(suggestedName: String) -> URL? {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        return panel.runModal() == .OK ? panel.url : nil
    }

    func openURL() -> URL? {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.message = String(localized: "Choose a Trellis backup")
        return panel.runModal() == .OK ? panel.url : nil
    }

    /// "12 tasks and 3 categories, exported 9 Dec 2026 at 10:00." — one sentence, so translators control its order
    /// and punctuation; the counts are their own plural keys.
    static func summaryLine(taskCount: Int, categoryCount: Int, exportedAt: Date) -> String {
        let tasks = String(localized: "\(taskCount) tasks", comment: "Import summary: number of tasks")
        let categories = String(localized: "\(categoryCount) categories", comment: "Import summary: number of categories")
        let date = exportedAt.formatted(date: .abbreviated, time: .shortened)
        return String(localized: "\(tasks) and \(categories), exported \(date).",
                      comment: "Import dialog: “12 tasks and 3 categories, exported ‹date›.”; arguments: the counts, the backup's date")
    }

    func askImportChoice(_ summary: ImportSummary) -> ImportDecision {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = String(localized: "Import this backup?")
        var details = Self.summaryLine(taskCount: summary.taskCount, categoryCount: summary.categoryCount,
                                       exportedAt: summary.exportedAt)
        details += "\n\n" + String(localized:
            "Replace my tasks: everything in Trellis is replaced; your current tasks are saved to the Backups folder first.")
        details += "\n" + String(localized: "Add to my tasks: the backup's tasks are added after yours.")
        if summary.overlaps {
            details += "\n\n" + String(localized: "Some of these tasks are already in Trellis. Adding makes copies.")
        }
        alert.informativeText = details
        // Return adds (keeps everything); replacing is a deliberate click.
        alert.addButton(withTitle: String(localized: "Add to my tasks"))
        let replace = alert.addButton(withTitle: String(localized: "Replace my tasks"))
        replace.hasDestructiveAction = true
        replace.keyEquivalent = ""
        alert.addButton(withTitle: String(localized: "Cancel")).keyEquivalent = "\u{1b}"
        // Off by default: settings change only when asked, whichever button is pressed.
        if summary.hasSettings {
            alert.showsSuppressionButton = true
            alert.suppressionButton?.title = String(localized: "Also restore settings from this backup")
            alert.suppressionButton?.state = .off
        }
        let response = alert.runModal()
        let restoreSettings = summary.hasSettings && alert.suppressionButton?.state == .on
        switch response {
        case .alertFirstButtonReturn: return ImportDecision(choice: .add, restoreSettings: restoreSettings)
        case .alertSecondButtonReturn: return ImportDecision(choice: .replace, restoreSettings: restoreSettings)
        default: return ImportDecision(choice: .cancel)
        }
    }

    func showError(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = message
        alert.runModal()
    }

    func showInfo(_ message: String) {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = String(localized: "Backup imported")
        alert.informativeText = message
        alert.runModal()
    }
}
