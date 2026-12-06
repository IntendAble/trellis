import Foundation
import TrellisDomain

/// Filters, sort and search (BC-FILTER-*, BC-SORT-1, BC-FIND-1).
extension TaskListModel {
    static let rearrangeHint = String(localized: "Switch to Custom order to rearrange")

    var hasActiveFilters: Bool { activeFilters.isActive }

    /// The filters in effect: a remembered category that no longer exists counts as "All".
    var activeFilters: ListFilters {
        var active = filters
        if case .category(let id) = active.category, store.catalog.category(id) == nil { active.category = .all }
        return active
    }

    /// True for a row shown only because a descendant matches; such rows refuse changes.
    func isContextOnly(_ id: UUID) -> Bool {
        rows.first { $0.id == id }?.isContextOnly == true
    }

    /// Open tasks due today or overdue (the header's "N due" chip).
    var dueCount: Int {
        MenuBarCount.value(tree: store.tree, mode: .dueToday, now: clock?.now ?? store.currentDate(), calendar: calendar) ?? 0
    }

    // MARK: - Filters

    func setCategoryFilter(_ category: CategoryFilter) {
        changeFilters { $0.category = category }
    }

    func setMinimumPriority(_ priority: TaskPriority?) {
        changeFilters { $0.minimumPriority = priority }
    }

    func setCompletionFilter(_ completion: CompletionFilter) {
        changeFilters { $0.completion = completion }
    }

    func setDueOnly(_ dueOnly: Bool) {
        changeFilters { $0.dueOnly = dueOnly }
    }

    func clearFilters() {
        changeFilters { $0 = ListFilters() }
    }

    func setSort(_ sort: TaskSort) {
        guard sort != self.sort else { return }
        viewWillChange()
        self.sort = sort
        viewDidChange()
    }

    // MARK: - Search

    /// Results in tree order: visible tasks, or inside the Hidden area only hidden ones.
    var searchResults: [BreadcrumbRow] {
        store.tree.search(searchText, categories: store.catalog.ordered, inHiddenArea: isShowingHidden)
            .map { BreadcrumbRow(task: $0.task, breadcrumb: $0.breadcrumb) }
    }

    var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    func updateSearch(_ text: String) {
        // The field's binding can write the same text back when it ends editing; that changes nothing.
        guard text != searchText else { return }
        let wasSearching = isSearching
        if !wasSearching {
            commitOpenEditors()
            cancelDelete()
            dueEditorID = nil
            selectionBeforeSearch = selection
        }
        searchText = text
        searchHighlight = 0
        endSessionVisibility()
        if wasSearching, !isSearching { endSearch(restoringSelection: true) }
    }

    /// Clears the query and returns to the previous view and selection.
    func clearSearch() {
        guard !searchText.isEmpty else { return }
        let wasSearching = isSearching
        searchText = ""
        if wasSearching { endSearch(restoringSelection: true) }
    }

    /// Leaves the search and shows the task in the list (ancestors expanded, selected).
    func openSearchResult(_ id: UUID) {
        guard !isShowingHidden, store.tree.task(id) != nil else { return }
        searchText = ""
        endSearch(restoringSelection: false)
        reveal(id)
    }

    func moveSearchHighlight(by offset: Int) {
        let count = searchResults.count
        guard count > 0 else { return }
        searchHighlight = min(max(searchHighlight + offset, 0), count - 1)
    }

    func openHighlightedResult() {
        let results = searchResults
        guard results.indices.contains(searchHighlight) else { return }
        openSearchResult(results[searchHighlight].id)
    }

    /// ⌘F.
    func focusSearch() {
        commitOpenEditors()
        searchFocusRequest += 1
    }

    // MARK: - Private

    func explainBlockedRearrange() {
        showNotice(Self.rearrangeHint)
    }

    private func changeFilters(_ change: (inout ListFilters) -> Void) {
        var next = filters
        change(&next)
        guard next != filters else { return }
        viewWillChange()
        filters = next
        filterStore.save(next)
        viewDidChange()
    }

    /// Typed text is kept and session-only visibility ends whenever the view changes (BC-FILTER-4).
    private func viewWillChange() {
        commitOpenEditors()
        dueEditorID = nil
        endSessionVisibility()
    }

    /// Keeps the selection in view (expanding its ancestors if they are collapsed), or drops it when the new view
    /// doesn't show it as a selectable row.
    private func viewDidChange() {
        notice = nil
        guard let id = selection else { return }
        func selectable() -> Bool { rows.contains { $0.id == id && !$0.isContextOnly } }
        if selectable() { return }
        if store.tree.ancestors(of: id).contains(where: { !expanded.contains($0.id) }), !query.isFiltering {
            reveal(id)
        }
        if !selectable() { select(nil) }
    }

    private func endSearch(restoringSelection: Bool) {
        searchHighlight = 0
        if restoringSelection {
            let previous = selectionBeforeSearch
            select(previous.flatMap { id in rows.contains { $0.id == id && !$0.isContextOnly } ? id : nil })
        }
        selectionBeforeSearch = nil
    }
}
