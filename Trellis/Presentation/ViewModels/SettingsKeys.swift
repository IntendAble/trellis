/// `UserDefaults` keys owned by the app.
enum SettingsKeys {
    static let didSeedCategories = "didSeedDefaultCategories"
    static let completedDisplay = "completedTasksDisplay"
    static let defaultSort = "defaultSort"
    static let expandedTaskIDs = "expandedTaskIDs"
    static let menuBarCount = "menuBarCount"
    static let appearance = "appearance"
    static let categoryIndicator = "categoryIndicator"
    /// The popover's Pinned section is collapsed.
    static let pinnedCollapsed = "pinnedSectionCollapsed"
    /// Remembered popover filters (BC-FILTER-4).
    static let filterCategory = "filterCategory"
    static let filterMinimumPriority = "filterMinimumPriority"
    static let filterCompletion = "filterCompletion"
    static let filterDueOnly = "filterDueOnly"
    static let remindersEnabled = "remindersEnabled"
    /// Three minute offsets; -1 means "none".
    static let reminderOffsets = "reminderOffsets"
    /// Minutes after midnight when date-only tasks remind.
    static let reminderDateOnlyMinutes = "reminderDateOnlyMinutes"
    static let reminderSound = "reminderSound"
    static let reminderShowTitles = "reminderShowTitles"
    /// The first-start walkthrough was finished or skipped (BC-HELP-1).
    static let walkthroughSeen = "walkthroughSeen"
}
