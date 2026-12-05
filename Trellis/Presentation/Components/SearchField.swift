import SwiftUI

/// The popover's search field (BC-FIND-1). ⌘F focuses it; ↑/↓ move through results and Return opens one;
/// Escape clears the query, and a second Escape hands focus back to the list.
struct SearchField: View {
    let model: TaskListModel

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: Tokens.space1 + 2) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(model.isShowingHidden ? "Search hidden tasks" : "Search",
                      text: Binding(get: { model.searchText }, set: { model.updateSearch($0) }))
                .textFieldStyle(.plain)
                .focused($isFocused)
                .onKeyPress(phases: .down, action: handleKey)
            if !model.searchText.isEmpty {
                Button { model.clearSearch() } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Clear search"))
            }
        }
        .padding(.horizontal, Tokens.space2)
        .padding(.vertical, Tokens.space1 + 1)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: Tokens.fieldRadius))
        .overlay {
            RoundedRectangle(cornerRadius: Tokens.fieldRadius)
                .strokeBorder(isFocused ? Color.accentColor.opacity(0.6) : Color(nsColor: .separatorColor))
        }
        .padding(.horizontal, Tokens.space3)
        .padding(.bottom, Tokens.space2)
        .onChange(of: model.searchFocusRequest) { _, _ in
            DispatchQueue.main.async { isFocused = true }
        }
    }

    private func handleKey(_ press: KeyPress) -> KeyPress.Result {
        switch press.key {
        case .downArrow where model.isSearching:
            model.moveSearchHighlight(by: 1)
        case .upArrow where model.isSearching:
            model.moveSearchHighlight(by: -1)
        case .return where model.isSearching && !model.isShowingHidden:
            model.openHighlightedResult()
            model.listFocusRequest += 1
        case .escape:
            if model.searchText.isEmpty {
                model.listFocusRequest += 1
            } else {
                model.clearSearch()
            }
        default:
            return .ignored
        }
        return .handled
    }
}
