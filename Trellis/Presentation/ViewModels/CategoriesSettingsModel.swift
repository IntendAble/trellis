import Foundation
import Observation
import TrellisDomain

/// Settings → Categories: create, rename, recolour, re-icon, reorder and delete categories (BC-CAT-2, BC-CAT-4).
/// Changes are validated on a copy first, so a refused change shows its message here and never in the popover.
@MainActor
@Observable
final class CategoriesSettingsModel {
    let store: TaskStore
    private(set) var errorMessage: String?
    /// Names being typed, not saved yet. Saved on Return, focus loss, or when Settings closes.
    private(set) var editedNames: [UUID: String] = [:]

    /// Saves typed names when Trellis quits while Settings is open (the view's onDisappear comes too late).
    @ObservationIgnored nonisolated(unsafe) private var quitObserver: (any NSObjectProtocol)?

    init(store: TaskStore) {
        self.store = store
        quitObserver = NotificationCenter.default.addObserver(forName: .trellisWillQuit, object: nil, queue: nil) {
            [weak self] _ in
            MainActor.assumeIsolated { self?.commitPendingNames() }
        }
    }

    deinit {
        if let quitObserver { NotificationCenter.default.removeObserver(quitObserver) }
    }

    var categories: [TrellisDomain.Category] {
        store.catalog.ordered
    }

    /// Symbols offered in the picker. All exist on macOS 14.
    static let curatedSymbols = [
        "person", "briefcase", "folder", "book", "lightbulb", "tag", "house", "cart",
        "heart", "star", "flag", "bookmark", "calendar", "clock", "envelope", "phone",
        "gift", "airplane", "car", "bicycle", "figure.run", "dumbbell", "leaf", "pawprint",
        "fork.knife", "cup.and.saucer", "music.note", "gamecontroller", "paintbrush", "hammer",
        "wrench.and.screwdriver", "laptopcomputer", "chart.bar", "dollarsign.circle", "graduationcap",
        "stethoscope", "globe", "camera", "film", "sparkles",
    ]

    /// "New category", then "New category 2", "New category 3", … skipping names in use (ignoring case).
    func nextNewName() -> String {
        let base = String(localized: "New category")
        let taken = Set(categories.map { $0.name.lowercased() })
        if !taken.contains(base.lowercased()) { return base }
        var number = 2
        while taken.contains("\(base) \(number)".lowercased()) { number += 1 }
        return "\(base) \(number)"
    }

    /// Adds a category at the end and returns its id.
    @discardableResult
    func add() -> UUID? {
        let id = UUID()
        let name = nextNewName()
        let color = CategoryColor.allCases[categories.count % CategoryColor.allCases.count]
        return apply { catalog, now in
            try catalog.add(name: name, symbolName: "tag", color: color, id: id, now: now)
        } ? id : nil
    }

    /// Returns false (and sets `errorMessage`) when the name is empty or already used.
    @discardableResult
    func rename(_ id: UUID, to name: String) -> Bool {
        apply { catalog, now in try catalog.rename(id, to: name, now: now) }
    }

    /// What the name field shows: the typed name, or the stored one.
    func displayName(_ id: UUID) -> String {
        editedNames[id] ?? store.catalog.category(id)?.name ?? ""
    }

    func editName(_ id: UUID, _ text: String) {
        editedNames[id] = text
    }

    /// Saves the typed name. Either way the field then shows the stored name (reverted when refused).
    @discardableResult
    func commitName(_ id: UUID) -> Bool {
        guard let text = editedNames.removeValue(forKey: id) else { return true }
        guard text != store.catalog.category(id)?.name else { return true }
        return rename(id, to: text)
    }

    /// Called when Settings closes, so typed names are never lost.
    func commitPendingNames() {
        for id in Array(editedNames.keys) { commitName(id) }
    }

    func setSymbol(_ id: UUID, _ symbol: String) {
        apply { catalog, now in try catalog.setSymbol(id, symbol, now: now) }
    }

    func setColor(_ id: UUID, _ color: CategoryColor) {
        apply { catalog, now in try catalog.setColor(id, color, now: now) }
    }

    /// SwiftUI `onMove` semantics: `toOffset` is the destination before the moved row is removed.
    func move(fromOffsets: IndexSet, toOffset: Int) {
        guard let from = fromOffsets.first, fromOffsets.count == 1, categories.indices.contains(from) else { return }
        let target = toOffset > from ? toOffset - 1 : toOffset
        guard target != from else { return }
        let id = categories[from].id
        apply { catalog, now in try catalog.move(id, to: target, now: now) }
    }

    /// Tasks that would become uncategorized, including hidden and completed ones.
    func assignedTaskCount(_ id: UUID) -> Int {
        store.tree.allTasks.count { $0.categoryID == id }
    }

    func delete(_ id: UUID) {
        errorMessage = nil
        store.deleteCategory(id)
    }

    // MARK: - Private

    @discardableResult
    private func apply(_ edit: @escaping (inout CategoryCatalog, Date) throws -> Void) -> Bool {
        var probe = store.catalog
        do {
            try edit(&probe, Date())
        } catch {
            errorMessage = Self.message(for: error)
            return false
        }
        errorMessage = nil
        store.mutateCategories(edit)
        return true
    }

    private static func message(for error: any Error) -> String {
        switch error as? TaskTreeError {
        case .duplicateCategoryName: String(localized: "A category with this name already exists.")
        case .emptyTitle: String(localized: "Category names can't be empty.")
        default: String(localized: "Something went wrong. Try again.")
        }
    }
}
