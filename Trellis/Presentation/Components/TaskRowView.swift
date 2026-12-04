import AppKit
import SwiftUI
import TrellisDomain

/// One task in the outline. Stateless apart from the text being edited.
struct TaskRowView: View {
    let row: VisibleRow
    let isSelected: Bool
    let isEditing: Bool
    /// The title being typed while editing; owned by the model so it survives focus changes.
    @Binding var titleText: String
    /// Focus is owned by `TaskListView`; this row only declares which value means "my title field".
    let focus: FocusState<TaskListModel.FocusTarget?>.Binding
    let onToggle: () -> Void
    let onCommitTitle: (String) -> Void
    let onCancelEdit: () -> Void
    let onDisclosure: () -> Void
    /// Single click on the row (not on its checkbox or disclosure button).
    var onSelect: () -> Void = {}
    /// Double click on the row.
    var onEdit: () -> Void = {}
    /// Whether this row's notes editor is open.
    var isNotesOpen = false
    /// Opens or closes the notes editor.
    var onToggleNotes: () -> Void = {}
    /// The task's category, if it has one that exists.
    var category: TrellisDomain.Category?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var hasNotes: Bool { !row.task.notes.isEmpty }

    var body: some View {
        HStack(spacing: Tokens.rowGap) {
            disclosure
            checkbox
            title
            if let category, !isEditing {
                CategoryDot(color: category.color)
                    .opacity(row.task.isCompleted || row.isContextOnly ? 0.5 : 1)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            Spacer(minLength: Tokens.space1)
                .allowsHitTesting(false)
            PriorityMark(priority: row.task.priority)
                .allowsHitTesting(false)
            if hasNotes {
                notesButton
            }
            if row.hasChildren, !row.isExpanded, let progress = row.progress {
                ProgressRing(progress: progress)
                    .allowsHitTesting(false)
            }
        }
        .padding(.leading, Tokens.rowLeading + Tokens.inset(forDepth: row.depth))
        .padding(.trailing, Tokens.space3)
        .frame(minHeight: Tokens.rowHeight)
        .background {
            // Row clicks live on a layer *behind* the content, so the checkbox, disclosure and notes
            // buttons on top receive their own clicks. Title text and spacing don't take hits, so clicks
            // on them fall through to this layer.
            ZStack {
                if isSelected {
                    RoundedRectangle(cornerRadius: Tokens.selectionRadius)
                        .fill(Color.accentColor.opacity(0.16))
                        .padding(.horizontal, Tokens.space1)
                }
                // One tap gesture, using AppKit's click count: the first click selects at once,
                // the second click of a double click renames. Two competing tap gestures either
                // delayed selection or never recognized the double click.
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        if (NSApp.currentEvent?.clickCount ?? 1) >= 2 {
                            onEdit()
                        } else {
                            onSelect()
                        }
                    }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(row.task.title))
        .accessibilityValue(Text(Self.accessibilityValue(task: row.task, progress: row.progress, depth: row.depth, category: category)))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    @ViewBuilder
    private var disclosure: some View {
        if row.hasChildren {
            Button(action: onDisclosure) {
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(row.isExpanded ? 90 : 0))
                    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: row.isExpanded)
                    .frame(width: Tokens.disclosureWidth, height: Tokens.rowHeight)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(row.isExpanded ? Text("Collapse") : Text("Expand"))
        } else {
            Color.clear.frame(width: Tokens.disclosureWidth)
        }
    }

    private var checkbox: some View {
        Button(action: onToggle) {
            Image(systemName: row.task.isCompleted ? "checkmark.circle.fill" : "circle")
                .font(.system(size: Tokens.checkboxSize, weight: .regular))
                .foregroundStyle(row.task.isCompleted ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: Tokens.checkboxWidth)
        }
        .buttonStyle(.plain)
        .disabled(row.isContextOnly)
        .accessibilityLabel(row.task.isCompleted ? Text("Mark as not completed") : Text("Mark as completed"))
    }

    @ViewBuilder
    private var title: some View {
        if isEditing {
            TextField("Title", text: $titleText)
                .textFieldStyle(.plain)
                .font(titleFont)
                .focused(focus, equals: .title(row.id))
                .onSubmit { onCommitTitle(titleText) }
                .onExitCommand(perform: onCancelEdit)
        } else {
            Text(row.task.title)
                .font(titleFont)
                .strikethrough(row.task.isCompleted, color: .secondary)
                .foregroundStyle(row.task.isCompleted || row.isContextOnly ? .secondary : .primary)
                .lineLimit(2)
                .truncationMode(.tail)
                .allowsHitTesting(false)
        }
    }

    /// Shown only when a task has saved notes; opens or closes them. Add notes with ⌘I or the context menu.
    private var notesButton: some View {
        Button(action: onToggleNotes) {
            Image(systemName: "note.text")
                .font(.system(size: 11))
                .foregroundStyle(isNotesOpen ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.secondary))
                .frame(width: 18, height: Tokens.rowHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(isNotesOpen ? Text("Hide notes") : Text("Show notes"))
        .accessibilityLabel(isNotesOpen ? Text("Hide notes") : Text("Show notes"))
    }

    private var titleFont: Font {
        row.depth == 1 ? .body.weight(.medium) : .body
    }

    static func accessibilityValue(task: TaskItem, progress: TaskProgress?, depth: Int, category: TrellisDomain.Category?) -> String {
        var parts = [task.isCompleted ? String(localized: "Completed") : String(localized: "Not completed")]
        if let priority = PriorityMark.label(for: task.priority) { parts.append(priority) }
        if let category { parts.append(category.name) }
        if let progress {
            parts.append(String(localized: "subtasks done: \(progress.completed) of \(progress.total), level \(depth)"))
        }
        return parts.joined(separator: ", ")
    }
}
