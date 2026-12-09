import SwiftUI
import TrellisDomain

/// A task outside the outline (pinned section, search results): checkbox, title, breadcrumb, priority and due date.
/// Clicking it calls `onOpen` (show it in the list).
struct FlatTaskRow<Menu: View>: View {
    let model: TaskListModel
    let row: BreadcrumbRow
    let isHighlighted: Bool
    let onOpen: () -> Void
    @ViewBuilder var menu: () -> Menu

    private var task: TaskItem { row.task }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Tokens.rowGap) {
            Color.clear.frame(width: Tokens.disclosureWidth, height: 1)
            Button { model.toggleCompleted(task.id) } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: Tokens.checkboxSize))
                    .foregroundStyle(task.isCompleted ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
                    .frame(width: Tokens.checkboxWidth)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(task.isCompleted ? Text("Mark as not completed") : Text("Mark as completed"))

            VStack(alignment: .leading, spacing: 1) {
                Text(task.title)
                    .strikethrough(task.isCompleted, color: .secondary)
                    .foregroundStyle(task.isCompleted ? .secondary : .primary)
                    .lineLimit(1)
                if !row.breadcrumb.isEmpty {
                    Text(row.breadcrumb.joined(separator: " › "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .allowsHitTesting(false)
            Spacer(minLength: Tokens.space1)
            Group {
                PriorityMark(priority: task.priority)
                if let due = model.dueDisplay(for: task) {
                    DueLabel(display: due, isCompleted: task.isCompleted, isDimmed: false)
                }
            }
            .allowsHitTesting(false)
        }
        .padding(.leading, Tokens.rowLeading)
        .padding(.trailing, Tokens.space3)
        .padding(.vertical, Tokens.space1 + 1)
        .frame(minHeight: Tokens.rowHeight)
        .background {
            ZStack {
                if isHighlighted {
                    RoundedRectangle(cornerRadius: Tokens.selectionRadius)
                        .fill(Color.accentColor.opacity(0.16))
                        .padding(.horizontal, Tokens.space1)
                }
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture(perform: onOpen)
            }
        }
        .contextMenu(menuItems: menu)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Show in list"), onOpen)
        .accessibilityAddTraits(isHighlighted ? .isSelected : [])
        .accessibilityLabel(Text(task.title))
        .accessibilityValue(Text(([task.isCompleted ? String(localized: "Completed") : String(localized: "Not completed")]
            + (row.breadcrumb.isEmpty ? [] : [String(localized: "in \(row.breadcrumb.joined(separator: ", "))",
                                                                   comment: "VoiceOver: where a task sits; the argument is its parent tasks’ titles")])
            + [model.dueDisplay(for: task)?.spoken].compactMap { $0 }).joined(separator: ", ")))
    }
}
