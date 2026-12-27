import SwiftUI
import TrellisDomain

/// SwiftUI rows shown inside the outline table: the title being typed, the draft, `#tag` suggestions and the
/// notes editor. Each lives in its own hosting view, so it can't use the list's `FocusState`: it keeps its own
/// and takes focus when the model's focus target is one of its fields.
struct HostedRow: View {
    let item: OutlineItem
    let model: TaskListModel
    let theme: Theme
    let style: CategoryIndicatorStyle
    let onHeight: (CGFloat) -> Void

    @FocusState private var focus: TaskListModel.FocusTarget?

    var body: some View {
        content
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { onHeight($0) }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .environment(\.theme, theme)
            .onChange(of: model.focusTarget, initial: true) { _, target in
                guard owns(target) else { return }
                // On the next turn: a field asked to take focus in the update that inserts it isn't in the window yet.
                DispatchQueue.main.async { if focus != target { focus = target } }
            }
    }

    private func owns(_ target: TaskListModel.FocusTarget) -> Bool {
        switch (item, target) {
        case (.editing(let id, _), .title(let target)): id == target
        case (.draft(let id, _), .draft(let target)): id == target
        case (.notes(let id, _), .notes(let target)): id == target
        default: false
        }
    }

    @ViewBuilder
    private var content: some View {
        switch item {
        case .task:
            EmptyView()
        case .editing(let id, _):
            if let row = model.rows.first(where: { $0.id == id }) {
                editingRow(row)
            }
        case .draft(let id, let depth):
            DraftRowView(
                depth: depth,
                text: Binding(get: { model.draft?.text ?? "" }, set: { model.updateDraft($0) }),
                focus: $focus,
                draftID: id,
                onCommit: { model.commitDraft() },
                onCancel: { model.finishDraft() },
                onTab: { model.acceptFirstTagSuggestion() }
            )
        case .tags(let depth):
            let suggestions = model.tagSuggestions
            if !suggestions.isEmpty {
                TagSuggestionsRow(depth: depth, suggestions: suggestions) { model.acceptTagSuggestion($0) }
            }
        case .notes(let id, let depth):
            if let row = model.rows.first(where: { $0.id == id }) {
                VStack(alignment: .leading, spacing: 0) {
                    NotesEditor(
                        text: Binding(get: { model.notesText }, set: { model.updateNotes($0) }),
                        focus: $focus,
                        taskID: id,
                        onClose: { model.closeNotesEditor() }
                    )
                    TaskDetailsBar(
                        task: row.task,
                        category: model.category(for: row.task),
                        categories: model.categories,
                        onPriority: { model.setPriority(id, $0) },
                        onCategory: { model.setCategory(id, $0) },
                        onPin: { model.setPinned(id, !row.task.isPinned) },
                        onHide: { model.hide(id) },
                        isContextOnly: row.isContextOnly
                    )
                }
                .padding(.leading, Tokens.titleX(forDepth: depth))
            }
        }
    }

    private func editingRow(_ row: VisibleRow) -> some View {
        TaskRowView(
            row: row,
            isSelected: model.selection == row.id,
            isEditing: true,
            titleText: Binding(get: { model.editingTitleText }, set: { model.updateEditingTitle($0) }),
            focus: $focus,
            onToggle: { model.toggleCompleted(row.id) },
            onCommitTitle: { model.commitTitle(row.id, $0) },
            onCancelEdit: { model.cancelEditingTitle() },
            onDisclosure: { model.toggleExpanded(row.id) },
            onTabInTitle: { model.acceptFirstTagSuggestion() },
            isNotesOpen: model.notesEditorID == row.id,
            onToggleNotes: { model.toggleNotesEditor(row.id) },
            category: model.category(for: row.task),
            due: model.dueDisplay(for: row.task),
            categoryStyle: style,
            categories: model.categories,
            onCategory: { model.setCategory(row.id, $0) }
        )
    }
}
