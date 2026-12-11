import Foundation
import TrellisDomain

/// The language Trellis's interface resolves to (it honours a per-app language set in System Settings), and the text
/// the app hands to the domain in that language (BC-I18N-1). The domain holds no translations.
enum AppLanguage {
    /// The interface language with the Mac's region, for formatting exported dates.
    static var locale: Locale {
        locale(language: Bundle.main.preferredLocalizations.first ?? "en", region: Locale.current.region?.identifier)
    }

    /// `language` with `region` added unless the language already names one (pt-BR).
    static func locale(language: String, region: String?) -> Locale {
        guard let region, Locale(identifier: language).region == nil else { return Locale(identifier: language) }
        return Locale(identifier: "\(language)_\(region)")
    }

    /// Category names seeded on first launch.
    static var defaultCategoryNames: DefaultCategoryNames {
        DefaultCategoryNames(
            personal: String(localized: "Personal", comment: "Default category name"),
            work: String(localized: "Work", comment: "Default category name"),
            projects: String(localized: "Projects", comment: "Default category name"),
            learning: String(localized: "Learning", comment: "Default category name"),
            ideas: String(localized: "Ideas", comment: "Default category name"))
    }

    /// Words in a Markdown export.
    static var markdownLabels: MarkdownLabels {
        MarkdownLabels(
            heading: { date in
                String(localized: "Trellis — \(date)", comment: "Markdown export heading; the argument is today's date")
            },
            due: { date in
                String(localized: "due \(date)", comment: "Markdown export: a task's due date; the argument is the date")
            },
            pinned: String(localized: "pinned", comment: "Markdown export: the task is pinned (lowercase mark)"),
            hidden: String(localized: "hidden", comment: "Markdown export: the task is hidden (lowercase mark)"))
    }

    /// Names given at import to a task or category whose name is empty.
    static var backupFallbacks: BackupFallbacks {
        BackupFallbacks(
            untitledTask: String(localized: "Untitled task", comment: "Name for an imported task with an empty title"),
            category: String(localized: "Category", comment: "Name for an imported category with an empty name"))
    }
}
