import SwiftUI

/// Settings → Shortcuts: a reference of the popover's keys (BC-KEY-1). Not editable.
struct ShortcutsSettingsView: View {
    struct Shortcut: Identifiable {
        let keys: String
        let action: LocalizedStringKey
        var id: String { keys }
    }

    static let sections: [(title: LocalizedStringKey, items: [Shortcut])] = [
        ("Tasks", [
            Shortcut(keys: "⌘N", action: "New task"),
            Shortcut(keys: "⇧⌘N", action: "New subtask of the selected task"),
            Shortcut(keys: String(localized: "Return", comment: "Key name (↩)"), action: "Rename the selected task"),
            Shortcut(keys: String(localized: "Space", comment: "Key name (space bar)"), action: "Complete or reopen"),
            Shortcut(keys: "⌘I", action: "Notes"),
            Shortcut(keys: "⌘D", action: "Due date"),
            Shortcut(keys: "⌥1…⌥9 / ⌥0", action: "Set a category (Settings order) / no category"),
            Shortcut(keys: String(localized: "⌫, ⌘⌫ or ⌦", comment: "Delete keys; translate only “or”"), action: "Delete (Return confirms a task with subtasks)"),
            Shortcut(keys: "⌘Z / ⇧⌘Z", action: "Undo / redo"),
        ]),
        ("Moving around", [
            Shortcut(keys: "↑ ↓", action: "Select the previous or next task"),
            Shortcut(keys: "← →", action: "Collapse or expand; ← on a subtask selects its parent"),
            Shortcut(keys: "Tab / ⇧Tab", action: "Indent / outdent (Custom order, no filters)"),
            Shortcut(keys: "⇧↑ ⇧↓", action: "Move among siblings (Custom order, no filters)"),
        ]),
        ("Search and app", [
            Shortcut(keys: String(localized: "Your choice", comment: "Shortcuts list: the key is set in Settings → General"),
                     action: "Open or close Trellis from any app (set in General)"),
            Shortcut(keys: "⌘F", action: "Search"),
            Shortcut(keys: String(localized: "Escape", comment: "Key name (esc)"), action: "Close what's open, clear the search, leave Hidden tasks, then close the popover"),
            Shortcut(keys: "⌘,", action: "Settings"),
            Shortcut(keys: "⌘Q", action: "Quit Trellis"),
        ]),
    ]

    var body: some View {
        Form {
            Text("Task keys work while the list has focus, not while you're typing.")
                .foregroundStyle(.secondary)
            ForEach(Array(Self.sections.enumerated()), id: \.offset) { _, section in
                Section(section.title) {
                    ForEach(section.items) { shortcut in
                        LabeledContent {
                            Text(shortcut.keys)
                                .font(.body.monospaced())
                                .foregroundStyle(.secondary)
                        } label: {
                            Text(shortcut.action)
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
