import Foundation
import Observation
import TrellisDomain

/// UI state of the task list and the intents views call. All task changes go through `TaskStore`.
@MainActor
@Observable
final class TaskListModel {
    let store: TaskStore
    @ObservationIgnored private let expansion: ExpansionStore

    private(set) var selection: UUID?
    private(set) var expanded: Set<UUID>
    /// Tasks created in this popover session; shown even if a filter would hide them (BC-CREATE-2).
    private(set) var alwaysVisible: Set<UUID> = []

    /// A task being typed but not created yet.
    struct Draft: Equatable {
        let parentID: UUID?
        var text: String
    }

    private(set) var draft: Draft?
    private(set) var editingTitleID: UUID?
    private(set) var notesEditorID: UUID?

    init(store: TaskStore, expansion: ExpansionStore) {
        self.store = store
        self.expansion = expansion
        expanded = expansion.load()
    }

    var query: TaskQuery {
        var query = TaskQuery()
        query.expanded = expanded
        query.alwaysVisible = alwaysVisible
        return query
    }

    var rows: [VisibleRow] {
        store.tree.visibleRows(query)
    }

    // MARK: - Selection

    func select(_ id: UUID?) {
        selection = id
    }

    /// Moves the selection among selectable rows (context rows are skipped), clamping at the ends.
    func moveSelection(by offset: Int) {
        let selectable = rows.filter { !$0.isContextOnly }.map(\.id)
        guard !selectable.isEmpty else { return selection = nil }
        guard let current = selection, let position = selectable.firstIndex(of: current) else {
            selection = offset >= 0 ? selectable.first : selectable.last
            return
        }
        selection = selectable[min(max(position + offset, 0), selectable.count - 1)]
    }

    // MARK: - Drafts

    /// ⌘N / "New task": a draft at the end of the root list.
    func beginRootDraft() {
        editingTitleID = nil
        draft = Draft(parentID: nil, text: "")
    }

    /// ⌘⇧N / "Add subtask". Does nothing when the parent is already at level 4.
    func beginSubtaskDraft(under id: UUID) {
        guard store.tree.canAddChild(to: id) else { return }
        editingTitleID = nil
        setExpanded(id, true)
        draft = Draft(parentID: id, text: "")
    }

    func updateDraft(_ text: String) {
        draft?.text = text
    }

    /// Creates the task and opens a fresh draft beside it, so typing can continue. Empty text cancels.
    func commitDraft() {
        guard let draft else { return }
        guard createTask(from: draft) else { return cancelDraft() }
        self.draft = Draft(parentID: draft.parentID, text: "")
    }

    func cancelDraft() {
        draft = nil
    }

    /// Where the draft row sits among `rows`: after the parent's last visible descendant, or at the end for roots.
    var draftRowIndex: Int? {
        guard let draft else { return nil }
        let rows = rows
        guard let parentID = draft.parentID else { return rows.count }
        guard let parentIndex = rows.firstIndex(where: { $0.id == parentID }) else { return nil }
        let parentDepth = rows[parentIndex].depth
        var end = parentIndex + 1
        while end < rows.count, rows[end].depth > parentDepth { end += 1 }
        return end
    }

    // MARK: - Editing

    func beginEditingTitle(_ id: UUID) {
        draft = nil
        selection = id
        editingTitleID = id
    }

    /// Empty or unchanged titles end editing without a change or an error (BC-EDIT-1).
    func commitTitle(_ id: UUID, _ text: String) {
        defer { editingTitleID = nil }
        guard let title = TitleNormalizer.normalize(text), title != store.tree.task(id)?.title else { return }
        store.mutateTasks { tree, now in try tree.rename(id, to: title, now: now) }
    }

    func cancelEditingTitle() {
        editingTitleID = nil
    }

    func toggleNotesEditor(_ id: UUID) {
        notesEditorID = notesEditorID == id ? nil : id
    }

    func commitNotes(_ id: UUID, _ notes: String) {
        guard let task = store.tree.task(id), task.notes != notes else { return }
        store.mutateTasks { tree, now in try tree.setNotes(id, notes, now: now) }
    }

    /// Called when the popover closes: keeps typed work, ends editing, forgets session-only visibility.
    func popoverDidClose() {
        if let draft { _ = createTask(from: draft) }
        draft = nil
        editingTitleID = nil
        alwaysVisible = []
    }

    // MARK: - Expansion

    func toggleExpanded(_ id: UUID) {
        setExpanded(id, !expanded.contains(id))
    }

    func setExpanded(_ id: UUID, _ isExpanded: Bool) {
        if isExpanded { expanded.insert(id) } else { expanded.remove(id) }
        expanded = expanded.filter { store.tree.task($0) != nil }
        expansion.save(expanded)
    }

    // MARK: - Private

    /// Returns true when a task was created.
    private func createTask(from draft: Draft) -> Bool {
        guard TitleNormalizer.normalize(draft.text) != nil else { return false }
        let id = UUID()
        store.mutateTasks { tree, now in
            try tree.create(title: draft.text, parentID: draft.parentID, id: id, now: now)
        }
        guard store.tree.task(id) != nil else { return false }
        alwaysVisible.insert(id)
        selection = id
        return true
    }
}
