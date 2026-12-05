import SwiftUI

/// Search results in place of the pinned section and list: a flat list in tree order with breadcrumbs.
struct SearchResultsView: View {
    let model: TaskListModel
    let maxHeight: CGFloat

    @State private var contentHeight: CGFloat = Tokens.rowHeight

    var body: some View {
        let results = model.searchResults
        if results.isEmpty {
            Text("No tasks match \u{201C}\(model.searchText.trimmingCharacters(in: .whitespacesAndNewlines))\u{201D}.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Tokens.space4)
                .padding(.vertical, Tokens.space4 * 2)
        } else {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { index, row in
                                FlatTaskRow(model: model, row: row, isHighlighted: index == model.searchHighlight,
                                            onOpen: { model.openSearchResult(row.id) }) {
                                    Button("Show in list") { model.openSearchResult(row.id) }
                                }
                                .id(row.id)
                            }
                        }
                        .padding(.vertical, Tokens.space1)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                    }
                    .frame(height: min(contentHeight, maxHeight))
                    .onChange(of: model.searchHighlight) { _, index in
                        if results.indices.contains(index) { proxy.scrollTo(results[index].id) }
                    }
                }
                Text("^[\(results.count) result](inflect: true)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, Tokens.space3)
                    .padding(.bottom, Tokens.space1)
            }
        }
    }
}
