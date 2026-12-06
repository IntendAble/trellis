import AppKit
import SwiftUI

/// Settings → Data: back up, import a backup, export Markdown or CSV (BC-DATA-1…3).
struct DataSettingsView: View {
    let model: DataTransferModel?

    var body: some View {
        Form {
            Section {
                row("Back up…", detail: "Every task, category and setting in one file Trellis can import again.") {
                    model?.export(.backup)
                }
                row("Import backup…", detail: "You choose whether to replace your tasks or add to them, and whether to restore settings.") {
                    Task { await model?.importBackup() }
                }
            } header: {
                Text("Back up and restore")
            }
            Section {
                row("Export as Markdown…", detail: "An outline with checkboxes, for notes and documents.") {
                    model?.export(.markdown)
                }
                row("Export as CSV…", detail: "One task per row, for spreadsheets.") {
                    model?.export(.csv)
                }
            } header: {
                Text("Export")
            } footer: {
                VStack(alignment: .leading, spacing: Tokens.space1) {
                    Text("Before replacing your tasks, Trellis saves them to its Backups folder. Exports and backups are plain files and aren't encrypted.")
                    if let directory = model?.backupsDirectory {
                        Button("Show Backups folder in Finder") {
                            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                            NSWorkspace.shared.activateFileViewerSelecting([directory])
                        }
                        .buttonStyle(.link)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .disabled(model?.isAvailable != true)
    }

    private func row(_ title: LocalizedStringKey, detail: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        LabeledContent {
            Button(title, action: action)
        } label: {
            Text(detail)
                .foregroundStyle(.secondary)
        }
    }
}
