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

    // MARK: - Expansion

    func toggleExpanded(_ id: UUID) {
        setExpanded(id, !expanded.contains(id))
    }

    func setExpanded(_ id: UUID, _ isExpanded: Bool) {
        if isExpanded { expanded.insert(id) } else { expanded.remove(id) }
        expanded = expanded.filter { store.tree.task($0) != nil }
        expansion.save(expanded)
    }
}
