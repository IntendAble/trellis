import SwiftUI
import TrellisDomain

/// "Pinned" above the list: pinned tasks as flat rows with their ancestors' titles (BC-PIN-1).
/// The rows are the same tasks as in the outline; clicking one reveals and selects it there.
struct PinnedSection: View {
    let model: TaskListModel
    /// Taller lists scroll inside the section, so the outline keeps most of the popover.
    static let maxHeight: CGFloat = 168

    @AppStorage(SettingsKeys.pinnedCollapsed) private var isCollapsed = false
    @State private var contentHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let rows = model.pinnedRows
        if !rows.isEmpty {
            VStack(spacing: 0) {
                header(count: rows.count)
                if !isCollapsed {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(rows) { row in
                                PinnedRowView(model: model, row: row)
                            }
                        }
                        .padding(.bottom, Tokens.space1)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                    }
                    .frame(height: min(contentHeight, Self.maxHeight))
                }
                Divider()
            }
        }
    }

    private func header(count: Int) -> some View {
        Button {
            if reduceMotion { isCollapsed.toggle() } else { withAnimation(.snappy(duration: 0.2)) { isCollapsed.toggle() } }
        } label: {
            HStack(spacing: Tokens.space1) {
                Text("Pinned")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Tokens.space3)
            .padding(.vertical, Tokens.space1 + 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Pinned, ^[\(count) task](inflect: true)"))
        .accessibilityValue(isCollapsed ? Text("Collapsed") : Text("Expanded"))
    }
}

/// One pinned task: checkbox, title, breadcrumb, priority and due date.
private struct PinnedRowView: View {
    let model: TaskListModel
    let row: BreadcrumbRow

    private var task: TaskItem { row.task }
    private var isSelected: Bool { model.selection == task.id }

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
                if isSelected {
                    RoundedRectangle(cornerRadius: Tokens.selectionRadius)
                        .fill(Color.accentColor.opacity(0.16))
                        .padding(.horizontal, Tokens.space1)
                }
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.commitOpenEditors()
                        model.reveal(task.id)
                    }
            }
        }
        .contextMenu {
            Button("Unpin") { model.setPinned(task.id, false) }
            Button("Hide") { model.hide(task.id) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Show in list")) {
            model.commitOpenEditors()
            model.reveal(task.id)
        }
        .accessibilityLabel(Text(task.title))
        .accessibilityValue(Text(([task.isCompleted ? String(localized: "Completed") : String(localized: "Not completed")]
            + (row.breadcrumb.isEmpty ? [] : [String(localized: "in \(row.breadcrumb.joined(separator: ", "))")])
            + [model.dueDisplay(for: task)?.spoken].compactMap { $0 }).joined(separator: ", ")))
    }
}
