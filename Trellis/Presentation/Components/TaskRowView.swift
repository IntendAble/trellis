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

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: Tokens.space1 + 2) {
            disclosure
            checkbox
            title
            Spacer(minLength: Tokens.space1)
            if row.hasChildren, !row.isExpanded, let progress = row.progress {
                ProgressRing(progress: progress)
            }
        }
        .padding(.leading, Tokens.rowLeading + Tokens.inset(forDepth: row.depth))
        .padding(.trailing, Tokens.space3)
        .frame(minHeight: Tokens.rowHeight)
        .background {
            // Row clicks live on a layer *behind* the content, so the checkbox and disclosure
            // buttons on top receive their own clicks. A gesture on the row itself would swallow them.
            ZStack {
                if isSelected {
                    RoundedRectangle(cornerRadius: Tokens.selectionRadius)
                        .fill(Color.accentColor.opacity(0.16))
                        .padding(.horizontal, Tokens.space1)
                }
                // Select on the first click without waiting out the double-click interval;
                // a double click then also opens rename (selecting first is harmless).
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(count: 1, perform: onSelect)
                    .simultaneousGesture(TapGesture(count: 2).onEnded(onEdit))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(row.task.title))
        .accessibilityValue(accessibilityValue)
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
        }
    }

    private var titleFont: Font {
        row.depth == 1 ? .body.weight(.medium) : .body
    }

    private var accessibilityValue: Text {
        let state = row.task.isCompleted ? Text("Completed") : Text("Not completed")
        guard let progress = row.progress else { return state }
        return Text("\(state), subtasks done: \(progress.completed) of \(progress.total), level \(row.depth)")
    }
}
