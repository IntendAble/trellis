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
        /// Each draft is a distinct focus target, so focus moves to the next draft after Return.
        let id = UUID()

        static func == (lhs: Draft, rhs: Draft) -> Bool {
            lhs.parentID == rhs.parentID && lhs.text == rhs.text
        }
    }

    private(set) var draft: Draft?
    private(set) var editingTitleID: UUID?
    private(set) var notesEditorID: UUID?
    /// The task whose due date popover is open. Changed only through `openDueEditor` / `finishDueEditor`.
    var dueEditorID: UUID?
    /// Called after a task gets a due date (reminders use it to ask for notification permission).
    @ObservationIgnored var onDueDateSet: (() -> Void)?
    /// Calendar for due dates; tests inject a fixed one.
    @ObservationIgnored var calendar: Calendar = .autoupdatingCurrent
    /// "Now" for due labels, refreshed at midnight; nil falls back to the store's clock.
    @ObservationIgnored var clock: DayClock?

    /// A parent waiting for the user to confirm deleting its branch.
    struct PendingDelete: Equatable {
        let id: UUID
        let title: String
        let descendantCount: Int
    }

    private(set) var pendingDelete: PendingDelete?
    /// The Hidden tasks area is showing in place of the list (BC-HIDE-2). Changed through `showHidden()` / `showList()`.
    var isShowingHidden = false

    // Filters, sort and search (TaskListModel+Filters). Changed only through the intents there.
    @ObservationIgnored let filterStore: FilterStore
    var filters: ListFilters
    var sort: TaskSort
    var searchText = ""
    /// Index of the search result Return opens.
    var searchHighlight = 0
    /// Selection when the search started, restored when it is cleared.
    @ObservationIgnored var selectionBeforeSearch: UUID?
    /// A short hint shown above the list ("Switch to Custom order to rearrange").
    var notice: String?
    /// Bumped by ⌘F; the search field takes focus when it changes.
    var searchFocusRequest = 0
    /// Bumped when the search field hands focus back to the list.
    var listFocusRequest = 0
    /// The search field has keyboard focus (set by `SearchField`).
    var isSearchFieldFocused = false
    /// Settings → General → Completed tasks; kept in sync by `syncSettings()`.
    private(set) var completedDisplay: CompletedDisplay
    /// The footer's "N completed" shows completed tasks in Hide mode until the popover closes.
    private(set) var revealCompleted = false
    /// How long a just-completed row stays in Hide mode before it leaves (0.6 s in the app; nil = at once).
    @ObservationIgnored var completionLinger: Duration?
    private(set) var lingering: Set<UUID> = []
    /// Each completion's linger has a generation, so an older timer can't end a newer linger early.
    @ObservationIgnored private var lingerGeneration: [UUID: Int] = [:]
    /// Bumped by each hint, so a repeated hint restarts its timer.
    private(set) var noticeToken = 0
    /// Bumped by `reveal`, so the list scrolls to the selection even when it didn't change.
    private(set) var scrollRequest = 0

    init(store: TaskStore, expansion: ExpansionStore) {
        self.store = store
        self.expansion = expansion
        expanded = expansion.load()
        filterStore = FilterStore(defaults: store.defaults)
        filters = filterStore.load()
        sort = store.defaults.string(forKey: SettingsKeys.defaultSort).flatMap(TaskSort.init(rawValue:)) ?? .custom
        completedDisplay = store.defaults.string(forKey: SettingsKeys.completedDisplay)
            .flatMap(CompletedDisplay.init(rawValue:)) ?? .showInPlace
    }

    var query: TaskQuery {
        var query = TaskQuery()
        query.expanded = expanded
        query.alwaysVisible = alwaysVisible
        let filters = activeFilters
        query.category = filters.category
        query.minimumPriority = filters.minimumPriority
        query.completion = filters.completion
        query.dueOnly = filters.dueOnly
        query.sort = sort
        query.completedDisplay = completedDisplay
        query.revealCompleted = revealCompleted
        query.lingering = lingering
        query.now = clock?.now ?? store.currentDate()
        query.calendar = calendar
        return query
    }

    /// The outline's rows. Views and intents read this many times per update (and SwiftUI re-runs bodies while
    /// scrolling and animating), so the last result is kept until the tree or the query changes.
    var rows: [VisibleRow] {
        let tree = store.tree
        let query = query
        if let cached = rowsCache, cached.query == query, cached.tree == tree { return cached.rows }
        let rows = tree.visibleRows(query)
        rowsCache = RowsCache(tree: tree, query: query, rows: rows)
        return rows
    }

    private struct RowsCache {
        let tree: TaskTree
        let query: TaskQuery
        let rows: [VisibleRow]
    }

    @ObservationIgnored private var rowsCache: RowsCache?

    /// Where keyboard focus belongs. `TaskListView` is the only place that applies it.
    enum FocusTarget: Hashable {
        case list
        case draft(UUID)
        case title(UUID)
        case notes(UUID)
    }

    var focusTarget: FocusTarget {
        if let draft { return .draft(draft.id) }
        if let id = editingTitleID { return .title(id) }
        if let id = notesEditorID { return .notes(id) }
        return .list
    }

    /// True while the user is typing (title, draft or notes); row shortcuts and app undo stand aside.
    var isEditingText: Bool {
        editingTitleID != nil || draft != nil || notesEditorID != nil || isSearchFieldFocused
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
        commitOpenEditors()
        cancelDelete()
        if isShowingHidden { showList() }
        draft = Draft(parentID: nil, text: "")
    }

    /// ⌘⇧N / "Add subtask". Does nothing when the parent is already at level 4.
    func beginSubtaskDraft(under id: UUID) {
        guard store.tree.canAddChild(to: id) else { return }
        commitOpenEditors()
        cancelDelete()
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

    /// Text of the title being edited; kept here so it survives focus changes and quitting.
    private(set) var editingTitleText = ""
    /// Text of the open notes editor.
    private(set) var notesText = ""

    func beginEditingTitle(_ id: UUID) {
        commitOpenEditors()
        guard let task = store.tree.task(id) else { return }
        selection = id
        editingTitleText = task.title
        editingTitleID = id
    }

    func updateEditingTitle(_ text: String) {
        editingTitleText = text
    }

    /// Empty or unchanged titles end editing without a change or an error (BC-EDIT-1).
    func commitTitle(_ id: UUID, _ text: String) {
        defer { editingTitleID = nil }
        // A #Name tag sets the category with the rename, as one undo step (BC-CAT-3); not on context-only rows.
        guard let task = store.tree.task(id) else { return }
        let parsed = isContextOnly(id)
            ? CategoryTag.Parsed(title: text, categoryID: nil)
            : parseTags(text, ignoringTagsIn: task.title)
        guard let title = TitleNormalizer.normalize(parsed.title) else { return }
        let renames = title != task.title
        let categoryID = parsed.categoryID
        let recategorizes = categoryID.map { store.tree.categoryDiffers(in: id, from: $0) } ?? false
        guard renames || recategorizes else { return }
        store.mutateTasks { tree, now in
            if renames { try tree.rename(id, to: title, now: now) }
            if recategorizes { try tree.setCategory(id, categoryID, now: now) }
        }
    }

    func cancelEditingTitle() {
        editingTitleID = nil
    }

    /// Opens notes for `id`, or saves and closes them if they are already open.
    func toggleNotesEditor(_ id: UUID) {
        if notesEditorID == id { return closeNotesEditor() }
        commitOpenEditors()
        guard let task = store.tree.task(id) else { return }
        notesText = task.notes
        notesEditorID = id
    }

    func updateNotes(_ text: String) {
        notesText = text
    }

    /// Saves and closes the notes editor.
    func closeNotesEditor() {
        guard let id = notesEditorID else { return }
        notesEditorID = nil
        commitNotes(id, notesText)
    }

    func commitNotes(_ id: UUID, _ notes: String) {
        guard let task = store.tree.task(id), task.notes != notes else { return }
        store.mutateTasks { tree, now in try tree.setNotes(id, notes, now: now) }
    }

    /// Saves whatever is being typed (draft, title, notes) and closes those editors.
    /// Called before another editor opens, when the list takes focus, when the popover closes and before quitting,
    /// so typed text is never lost and no editor stays open without focus.
    func commitOpenEditors() {
        if let draft {
            self.draft = nil
            _ = createTask(from: draft)
        }
        if let id = editingTitleID {
            commitTitle(id, editingTitleText)
        }
        closeNotesEditor()
    }

    /// Escape on a draft: keeps typed text as a task (BC-EDIT-3) and stops drafting; an empty draft just closes.
    func finishDraft() {
        guard let draft else { return }
        self.draft = nil
        _ = createTask(from: draft)
    }

    /// Completed tasks left out by the Hide setting ("N completed" in the footer); 0 when nothing is left out.
    var hiddenCompletedCount: Int {
        store.tree.hiddenCompletedCount(query)
    }

    /// Re-reads settings changed in the Settings window (called when the popover appears and when they change).
    func syncSettings() {
        let display = store.defaults.string(forKey: SettingsKeys.completedDisplay)
            .flatMap(CompletedDisplay.init(rawValue:)) ?? .showInPlace
        setCompletedDisplay(display)
    }

    /// Switching the setting ends a "N completed" reveal.
    func setCompletedDisplay(_ display: CompletedDisplay) {
        guard display != completedDisplay else { return }
        changeKeepingSelection {
            completedDisplay = display
            revealCompleted = false
        }
    }

    /// "N completed": shows or again leaves out completed tasks (Hide mode) until the popover closes.
    func toggleRevealCompleted() {
        changeKeepingSelection { revealCompleted.toggle() }
    }

    /// Tasks created in this view stop being kept visible (the view changed).
    func endSessionVisibility() {
        alwaysVisible = []
    }

    /// Asks the list to scroll to the selection.
    func requestScroll() {
        scrollRequest += 1
    }

    /// Shows a hint above the list; a repeat restarts its timer.
    func showNotice(_ text: String) {
        notice = text
        noticeToken += 1
    }

    /// Keeps a task shown in the current view even if the filters wouldn't (until the view changes).
    func keepVisible(_ id: UUID) {
        alwaysVisible.insert(id)
    }

    /// Called when the popover closes: keeps typed work, ends editing, forgets session-only visibility.
    func popoverDidClose() {
        commitOpenEditors()
        clearSearch()
        notice = nil
        // Rows kept only for this session go away; the selection mustn't stay on one of them (⌫ would act unseen).
        changeKeepingSelection {
            lingering = []
            alwaysVisible = []
            revealCompleted = false
        }
        isShowingHidden = false
    }

    // MARK: - Structure and completion

    /// Context-only rows refuse completion at the outline (disabled checkbox, Space); pinned rows and search
    /// results aren't filtered, so they may complete any task.
    func toggleCompleted(_ id: UUID) {
        guard let task = store.tree.task(id) else { return }
        let completing = !task.isCompleted
        // Pause only when the row is about to leave: Hide mode removes a completed task once its top-level task is done.
        let topLevelDoneAfter = task.parentID == nil || store.tree.ancestors(of: id).first?.isCompleted == true
        if completing, topLevelDoneAfter, let linger = completionLinger, completedDisplay == .hide, !revealCompleted,
           activeFilters.completion == .any {
            lingering.insert(id)
            let generation = (lingerGeneration[id] ?? 0) + 1
            lingerGeneration[id] = generation
            Task { [weak self] in
                try? await Task.sleep(for: linger)
                self?.endLinger(id, generation: generation)
            }
        }
        changeKeepingSelection {
            store.mutateTasks { tree, now in try tree.setCompleted(id, completing, now: now) }
        }
    }

    /// "Mark done" from a notification: completes the task (never reopens it) with the list's bookkeeping, so the
    /// selection and an open editor follow a row that leaves the view. False when the store refused the change.
    func completeFromReminder(_ id: UUID) -> Bool {
        guard let task = store.tree.task(id) else { return true }
        guard !task.isCompleted else { return true }
        var accepted = true
        changeKeepingSelection {
            accepted = store.mutateTasks { tree, now in try tree.setCompleted(id, true, now: now) }
        }
        return accepted
    }

    /// The just-completed row leaves now (Hide mode); the selection moves on if it was on it.
    private func endLinger(_ id: UUID, generation: Int) {
        guard lingering.contains(id), lingerGeneration[id] == generation else { return }
        lingerGeneration[id] = nil
        changeKeepingSelection { lingering.remove(id) }
    }

    /// Indent, outdent and drag need Custom order with no filter and no search (BC-HIER-4).
    var allowsStructuralEdits: Bool {
        query.allowsStructuralEdits && !isSearching
    }

    func canIndent(_ id: UUID) -> Bool {
        allowsStructuralEdits && store.tree.canIndent(id)
    }

    func canOutdent(_ id: UUID) -> Bool {
        allowsStructuralEdits && store.tree.canOutdent(id)
    }

    func indent(_ id: UUID) {
        guard allowsStructuralEdits else { return explainBlockedRearrange() }
        guard store.tree.canIndent(id) else { return }
        store.mutateTasks { tree, now in try tree.indent(id, now: now) }
        revealParent(of: id)
    }

    func outdent(_ id: UUID) {
        guard allowsStructuralEdits else { return explainBlockedRearrange() }
        guard store.tree.canOutdent(id) else { return }
        store.mutateTasks { tree, now in try tree.outdent(id, now: now) }
    }

    func move(_ id: UUID, to target: DropTarget) {
        store.mutateTasks { tree, now in try tree.move(id, toParent: target.parentID, at: target.index, now: now) }
        revealParent(of: id)
    }

    /// Shift+↑/↓: moves a task one place among its siblings. Does nothing at either end.
    func moveAmongSiblings(_ id: UUID, by offset: Int) {
        guard allowsStructuralEdits else { return explainBlockedRearrange() }
        guard let task = store.tree.task(id) else { return }
        let siblingCount = store.tree.children(of: task.parentID).count
        let target = task.sortIndex + offset
        guard target >= 0, target < siblingCount else { return }
        store.mutateTasks { tree, now in try tree.move(id, toParent: task.parentID, at: target, now: now) }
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

    /// A pending delete confirmation is dropped: the change may have moved or removed its task.
    func undo() {
        cancelDelete()
        changeKeepingSelection { store.undo() }
        dropStaleReferences()
    }

    func redo() {
        cancelDelete()
        changeKeepingSelection { store.redo() }
        dropStaleReferences()
    }

    /// Runs a task change, then keeps the selection and open editors on rows that are still shown: a filter can
    /// drop a row the change touched (completing under "Open", recategorizing under a category filter).
    func changeKeepingSelection(_ change: () -> Void) {
        let before = rows.filter { !$0.isContextOnly }.map(\.id)
        change()
        guard !isSearching else { return }
        let now = rows
        let shown = Set(now.map(\.id))
        let selectable = Set(now.filter { !$0.isContextOnly }.map(\.id))
        if let id = notesEditorID, !shown.contains(id) { closeNotesEditor() }
        if let id = editingTitleID, !shown.contains(id) { commitTitle(id, editingTitleText) }
        if let id = dueEditorID, !shown.contains(id) { dueEditorID = nil }
        guard let id = selection, !selectable.contains(id) else { return }
        let position = before.firstIndex(of: id) ?? before.count
        selection = before[min(position + 1, before.count)...].first(where: selectable.contains)
            ?? before[..<position].last(where: selectable.contains)
    }

    // MARK: - Expansion

    func toggleExpanded(_ id: UUID) {
        setExpanded(id, !expanded.contains(id))
    }

    func setExpanded(_ id: UUID, _ isExpanded: Bool) {
        if isExpanded { expanded.insert(id) } else { expanded.remove(id) }
        expanded = expanded.filter { store.tree.task($0) != nil }
        expansion.save(expanded)
        // A draft whose parent just got hidden would block keys invisibly; keep its text instead.
        if let parentID = draft?.parentID, !expanded.contains(parentID) || draftRowIndex == nil { commitOpenEditors() }
    }

    // MARK: - Private

    private func performDelete(_ id: UUID) {
        moveSelectionOffBranch(of: id)
        store.mutateTasks { tree, _ in try tree.deleteSubtree(id) }
        dropStaleReferences()
    }

    /// When the selection is `id` or inside its branch, selects the next visible row outside it (else the previous).
    func moveSelectionOffBranch(of id: UUID) {
        let branch = Set([id] + store.tree.descendants(of: id).map(\.id))
        guard let selection, branch.contains(selection) else { return }
        let selectable = rows.filter { !$0.isContextOnly }.map(\.id)
        guard let position = selectable.firstIndex(of: id) else {
            // The task isn't on screen (a collapsed ancestor): select the nearest ancestor that is.
            self.selection = store.tree.ancestors(of: id).reversed().first { selectable.contains($0.id) }?.id
            return
        }
        let after = selectable[position...].first { !branch.contains($0) }
        let before = selectable[..<position].last { !branch.contains($0) }
        self.selection = after ?? before
    }

    /// Keeps a moved or indented task visible by expanding its new parent.
    private func revealParent(of id: UUID) {
        if let parentID = store.tree.task(id)?.parentID, !expanded.contains(parentID) {
            setExpanded(parentID, true)
        }
    }

    /// Clears UI references to tasks that no longer exist or are now hidden (undo and redo can hide a task),
    /// so row keys never act on a task that isn't on screen.
    private func dropStaleReferences() {
        let tree = store.tree
        func gone(_ id: UUID) -> Bool { tree.task(id) == nil || tree.isEffectivelyHidden(id) }
        if let id = selection, gone(id) { selection = nil }
        if let id = editingTitleID, gone(id) { editingTitleID = nil }
        if let id = notesEditorID, gone(id) { notesEditorID = nil }
        if let id = dueEditorID, gone(id) { dueEditorID = nil }
        if let parentID = draft?.parentID, gone(parentID) { draft = nil }
        if isSearching { searchHighlight = min(searchHighlight, max(searchResults.count - 1, 0)) }
    }

    /// Returns true when a task was created.
    private func createTask(from draft: Draft) -> Bool {
        let parsed = parseTags(draft.text)
        guard TitleNormalizer.normalize(parsed.title) != nil else { return false }
        let id = UUID()
        // A #Name tag wins; otherwise a subtask takes its parent's category (BC-CAT-3) and a root task created while
        // one category is filtered gets that category (BC-CREATE-2).
        var categoryID: UUID?
        if let tagged = parsed.categoryID {
            categoryID = tagged
        } else if let parentID = draft.parentID {
            categoryID = store.tree.task(parentID)?.categoryID
        } else if case .category(let filtered) = activeFilters.category {
            categoryID = filtered
        }
        store.mutateTasks { tree, now in
            try tree.create(title: parsed.title, parentID: draft.parentID, categoryID: categoryID, id: id, now: now)
        }
        guard store.tree.task(id) != nil else { return false }
        alwaysVisible.insert(id)
        selection = id
        return true
    }
}
