import SwiftUI
import TrellisDomain

/// Categories matching the `#tag` being typed, shown under the row being edited (BC-CAT-3).
/// Click a chip, or press Tab for the first, to complete the tag.
struct TagSuggestionsRow: View {
    let depth: Int
    let suggestions: [TrellisDomain.Category]
    let onPick: (TrellisDomain.Category) -> Void

    var body: some View {
        HStack(spacing: Tokens.space1) {
            ForEach(suggestions, id: \.id) { category in
                Button { onPick(category) } label: {
                    HStack(spacing: 4) {
                        CategoryDot(color: category.color)
                        Text(verbatim: category.name)
                            .lineLimit(1)
                    }
                    .font(.callout)
                    .padding(.horizontal, Tokens.space2)
                    .padding(.vertical, 2)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .help(Text("Set category to \(category.name)"))
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, Tokens.titleX(forDepth: depth))
        .padding(.trailing, Tokens.space3)
        .padding(.bottom, Tokens.space1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("Category suggestions"))
    }
}
