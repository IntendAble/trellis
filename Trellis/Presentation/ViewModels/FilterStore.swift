import Foundation
import TrellisDomain

/// The popover's filters (BC-FILTER-*). Sort is not a filter: it starts from the default sort each launch.
struct ListFilters: Equatable {
    var category: CategoryFilter = .all
    var minimumPriority: TaskPriority?
    var completion: CompletionFilter = .any
    /// Open tasks due today or overdue.
    var dueOnly = false

    var isActive: Bool { self != ListFilters() }
}

/// Remembers the filters between launches. UI state only.
struct FilterStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func load() -> ListFilters {
        var filters = ListFilters()
        switch defaults.string(forKey: SettingsKeys.filterCategory) {
        case "uncategorized"?: filters.category = .uncategorized
        case let raw?: filters.category = UUID(uuidString: raw).map(CategoryFilter.category) ?? .all
        case nil: break
        }
        if defaults.object(forKey: SettingsKeys.filterMinimumPriority) != nil {
            filters.minimumPriority = TaskPriority(rawValue: defaults.integer(forKey: SettingsKeys.filterMinimumPriority))
        }
        filters.completion = defaults.string(forKey: SettingsKeys.filterCompletion).flatMap(CompletionFilter.init(rawValue:)) ?? .any
        filters.dueOnly = defaults.bool(forKey: SettingsKeys.filterDueOnly)
        return filters
    }

    func save(_ filters: ListFilters) {
        switch filters.category {
        case .all: defaults.removeObject(forKey: SettingsKeys.filterCategory)
        case .uncategorized: defaults.set("uncategorized", forKey: SettingsKeys.filterCategory)
        case .category(let id): defaults.set(id.uuidString, forKey: SettingsKeys.filterCategory)
        }
        if let minimum = filters.minimumPriority {
            defaults.set(minimum.rawValue, forKey: SettingsKeys.filterMinimumPriority)
        } else {
            defaults.removeObject(forKey: SettingsKeys.filterMinimumPriority)
        }
        defaults.set(filters.completion.rawValue, forKey: SettingsKeys.filterCompletion)
        defaults.set(filters.dueOnly, forKey: SettingsKeys.filterDueOnly)
    }
}
