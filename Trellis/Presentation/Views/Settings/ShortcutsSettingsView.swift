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
            Shortcut(keys: "Return", action: "Rename the selected task"),
            Shortcut(keys: "Space", action: "Complete or reopen"),
            Shortcut(keys: "⌘I", action: "Notes"),
            Shortcut(keys: "⌘D", action: "Due date"),
            Shortcut(keys: "⌫ or ⌘⌫", action: "Delete"),
            Shortcut(keys: "⌘Z / ⇧⌘Z", action: "Undo / redo"),
        ]),
        ("Moving around", [
            Shortcut(keys: "↑ ↓", action: "Select the previous or next task"),
            Shortcut(keys: "← →", action: "Collapse or expand; ← on a subtask selects its parent"),
            Shortcut(keys: "Tab / ⇧Tab", action: "Indent / outdent"),
            Shortcut(keys: "⇧↑ ⇧↓", action: "Move up or down among siblings"),
        ]),
        ("Search and app", [
            Shortcut(keys: "⌘F", action: "Search"),
            Shortcut(keys: "Escape", action: "Close what's open, clear the search, then close the popover"),
            Shortcut(keys: "⌘,", action: "Settings"),
            Shortcut(keys: "⌘Q", action: "Quit Trellis"),
        ]),
    ]

    var body: some View {
        Form {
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
