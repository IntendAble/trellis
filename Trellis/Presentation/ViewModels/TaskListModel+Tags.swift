import Foundation
import TrellisDomain

/// `#Name` tags in titles (BC-CAT-3): parsing at commit, and suggestions while typing.
extension TaskListModel {
    /// Parses against the categories as they are now, so a deleted category leaves its tag as typed.
    /// Tags already in `oldTitle` (typed as text, kept before their category existed) are left as text, so
    /// renaming for a typo never recategorizes a task.
    func parseTags(_ text: String, ignoringTagsIn oldTitle: String = "") -> CategoryTag.Parsed {
        let candidates = categories.filter { oldTitle.range(of: "#" + $0.name, options: .caseInsensitive) == nil }
        return CategoryTag.parse(text, categories: candidates)
    }

    /// Categories matching the tag being typed at the end of the draft (when one is open) or the title being edited.
    var tagSuggestions: [TrellisDomain.Category] {
        guard let text = tagText else { return [] }
        return CategoryTag.suggestions(for: text, categories: categories)
    }

    /// Completes the tag being typed as `#‹name› `.
    func acceptTagSuggestion(_ category: TrellisDomain.Category) {
        guard let text = tagText else { return }
        let completed = CategoryTag.complete(text, with: category)
        if draft != nil {
            updateDraft(completed)
        } else {
            updateEditingTitle(completed)
        }
    }

    /// Tab in a title field: completes the first suggestion. False when there is none, so Tab keeps its usual job.
    func acceptFirstTagSuggestion() -> Bool {
        guard let first = tagSuggestions.first else { return false }
        acceptTagSuggestion(first)
        return true
    }

    private var tagText: String? {
        if let draft { return draft.text }
        return editingTitleID == nil ? nil : editingTitleText
    }
}
