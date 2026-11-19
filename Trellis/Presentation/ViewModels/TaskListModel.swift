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

    /// A parent waiting for the user to confirm deleting its branch.
    struct PendingDelete: Equatable {
        let id: UUID
        let title: String
        let descendantCount: Int
    }

    private(set) var pendingDelete: PendingDelete?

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

    /// True while the user is typing (title, draft or notes); row shortcuts and app undo stand aside.
    var isEditingText: Bool {
        editingTitleID != nil || draft != nil || notesEditorID != nil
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

    // MARK: - Structure and completion

    func toggleCompleted(_ id: UUID) {
        guard let task = store.tree.task(id) else { return }
        store.mutateTasks { tree, now in try tree.setCompleted(id, !task.isCompleted, now: now) }
    }

    func canIndent(_ id: UUID) -> Bool {
        query.allowsStructuralEdits && store.tree.canIndent(id)
    }

    func canOutdent(_ id: UUID) -> Bool {
        query.allowsStructuralEdits && store.tree.canOutdent(id)
    }

    func indent(_ id: UUID) {
        guard canIndent(id) else { return }
        store.mutateTasks { tree, now in try tree.indent(id, now: now) }
        revealParent(of: id)
    }

    func outdent(_ id: UUID) {
        guard canOutdent(id) else { return }
        store.mutateTasks { tree, now in try tree.outdent(id, now: now) }
    }

    func move(_ id: UUID, to target: DropTarget) {
        store.mutateTasks { tree, now in try tree.move(id, toParent: target.parentID, at: target.index, now: now) }
        revealParent(of: id)
    }

    // MARK: - Deleting

    /// Tasks without subtasks are deleted at once; parents wait for `confirmDelete()` (BC-DEL-1/2).
    func requestDelete(_ id: UUID) {
        guard let task = store.tree.task(id) else { return }
        let count = store.tree.descendantCount(of: id)
        if count == 0 {
            performDelete(id)
        } else {
            pendingDelete = PendingDelete(id: id, title: task.title, descendantCount: count)
        }
    }

    func confirmDelete() {
        guard let pendingDelete else { return }
        self.pendingDelete = nil
        performDelete(pendingDelete.id)
    }

    func cancelDelete() {
        pendingDelete = nil
    }

    // MARK: - Undo

    func undo() {
        store.undo()
        dropStaleReferences()
    }

    func redo() {
        store.redo()
        dropStaleReferences()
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

    private func performDelete(_ id: UUID) {
        let branch = Set([id] + store.tree.descendants(of: id).map(\.id))
        if let selection, branch.contains(selection) {
            let selectable = rows.filter { !$0.isContextOnly }.map(\.id)
            let position = selectable.firstIndex(of: id) ?? 0
            let after = selectable[position...].first { !branch.contains($0) }
            let before = selectable[..<position].last { !branch.contains($0) }
            self.selection = after ?? before
        }
        store.mutateTasks { tree, _ in try tree.deleteSubtree(id) }
        dropStaleReferences()
    }

    /// Keeps a moved or indented task visible by expanding its new parent.
    private func revealParent(of id: UUID) {
        if let parentID = store.tree.task(id)?.parentID, !expanded.contains(parentID) {
            setExpanded(parentID, true)
        }
    }

    /// Clears UI references to tasks that no longer exist.
    private func dropStaleReferences() {
        let tree = store.tree
        if let id = selection, tree.task(id) == nil { selection = nil }
        if let id = editingTitleID, tree.task(id) == nil { editingTitleID = nil }
        if let id = notesEditorID, tree.task(id) == nil { notesEditorID = nil }
        if let parentID = draft?.parentID, tree.task(parentID) == nil { draft = nil }
    }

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
