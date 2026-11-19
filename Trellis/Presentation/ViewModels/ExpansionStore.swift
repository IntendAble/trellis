import Foundation

/// Remembers which tasks are expanded between launches. UI state only; never stored in task records.
struct ExpansionStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func load() -> Set<UUID> {
        let raw = defaults.stringArray(forKey: SettingsKeys.expandedTaskIDs) ?? []
        return Set(raw.compactMap(UUID.init(uuidString:)))
    }

    func save(_ ids: Set<UUID>) {
        defaults.set(ids.map(\.uuidString).sorted(), forKey: SettingsKeys.expandedTaskIDs)
    }
}
