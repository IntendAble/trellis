import SwiftUI
import TrellisDomain

/// "Pinned" above the list: pinned tasks as flat rows with their ancestors' titles (BC-PIN-1).
/// The rows are the same tasks as in the outline; clicking one reveals and selects it there.
struct PinnedSection: View {
    let model: TaskListModel
    /// Taller lists scroll inside the section, so the outline keeps most of the popover.
    static let maxHeight: CGFloat = 168

    @AppStorage(SettingsKeys.pinnedCollapsed) private var isCollapsed = false
    @State private var contentHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let rows = model.pinnedRows
        if !rows.isEmpty {
            VStack(spacing: 0) {
                header(count: rows.count)
                if !isCollapsed {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(rows) { row in
                                FlatTaskRow(model: model, row: row, isHighlighted: model.selection == row.id,
                                            onOpen: { model.commitOpenEditors(); model.reveal(row.id) }) {
                                    Button("Unpin") { model.setPinned(row.id, false) }
                                    Button("Hide") { model.hide(row.id) }
                                }
                            }
                        }
                        .padding(.bottom, Tokens.space1)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
                    }
                    .frame(height: min(contentHeight, Self.maxHeight))
                }
                Divider()
            }
        }
    }

    private func header(count: Int) -> some View {
        Button {
            if reduceMotion { isCollapsed.toggle() } else { withAnimation(.snappy(duration: 0.2)) { isCollapsed.toggle() } }
        } label: {
            HStack(spacing: Tokens.space1) {
                Text("Pinned")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.tertiary)
                    .rotationEffect(.degrees(isCollapsed ? 0 : 90))
                Spacer(minLength: 0)
            }
            .padding(.horizontal, Tokens.space3)
            .padding(.vertical, Tokens.space1 + 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Pinned, ^[\(count) task](inflect: true)"))
        .accessibilityValue(isCollapsed ? Text("Collapsed") : Text("Expanded"))
    }
}
