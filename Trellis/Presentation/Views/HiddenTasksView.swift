import SwiftUI
import TrellisDomain

/// "Hidden tasks", shown in place of the list (BC-HIDE-2): tasks hidden by themselves, newest first,
/// each with Restore and Delete…. Escape or Back returns to the list.
struct HiddenTasksView: View {
    let model: TaskListModel
    let maxHeight: CGFloat

    @FocusState private var isFocused: Bool
    @State private var contentHeight: CGFloat = Tokens.rowHeight

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button { model.showList() } label: {
                    Label("Back", systemImage: "chevron.left")
                }
                .buttonStyle(.borderless)
                Spacer()
                Text("Hidden tasks")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, Tokens.space3)
            .padding(.vertical, Tokens.space2)
            Divider()
            let rows = model.isSearching ? model.searchResults : model.hiddenRows
            if rows.isEmpty, model.isSearching {
                Text("No hidden tasks match \u{201C}\(model.searchText.trimmingCharacters(in: .whitespacesAndNewlines))\u{201D}.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, Tokens.space4 * 2)
            } else if rows.isEmpty {
                Text("No hidden tasks. Hide a task from its menu to tuck it away here.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, Tokens.space4)
                    .padding(.vertical, Tokens.space4 * 2)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(rows) { row in
                            HiddenRowView(model: model, row: row)
                        }
                    }
                    .padding(.vertical, Tokens.space1)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                }
                .frame(height: min(contentHeight, maxHeight))
            }
        }
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onAppear { DispatchQueue.main.async { if !model.isSearchFieldFocused { isFocused = true } } }
        .onChange(of: model.listFocusRequest) { _, _ in DispatchQueue.main.async { isFocused = true } }
        .onKeyPress(phases: .down) { press in
            guard let command = KeyMapping.command(key: press.key, characters: press.characters, modifiers: press.modifiers)
            else { return .ignored }
            return model.handle(command, textFieldFocused: false) ? .handled : .ignored
        }
    }
}

private struct HiddenRowView: View {
    @Environment(\.theme) private var theme
    let model: TaskListModel
    let row: BreadcrumbRow

    var body: some View {
        HStack(spacing: Tokens.space2) {
            VStack(alignment: .leading, spacing: 1) {
                Text(row.task.title)
                    .strikethrough(row.task.isCompleted, color: .secondary)
                    .foregroundStyle(row.task.isCompleted ? .secondary : .primary)
                    .lineLimit(1)
                if !row.breadcrumb.isEmpty {
                    Text(row.breadcrumb.joined(separator: " › "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: Tokens.space2)
            if row.task.isHidden {
                Button("Restore") { model.restore(row.id) }
                    .buttonStyle(.borderless)
            } else {
                Text("In a hidden task")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
            Menu {
                Button("Delete…", role: .destructive) { model.requestDelete(row.id) }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(Text("More actions for \(row.task.title)"))
        }
        .padding(.leading, Tokens.space3 + Tokens.space1)
        .padding(.trailing, Tokens.space3)
        .padding(.vertical, Tokens.space1 + 1)
        .frame(minHeight: theme.rowHeight)
    }
}
