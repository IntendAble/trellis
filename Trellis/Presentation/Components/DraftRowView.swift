import SwiftUI

/// The row being typed for a new task. Return creates it; Escape cancels.
struct DraftRowView: View {
    @Environment(\.theme) private var theme
    let depth: Int
    @Binding var text: String
    /// Focus is owned by `TaskListView`; this row only declares which value means "me".
    let focus: FocusState<TaskListModel.FocusTarget?>.Binding
    let draftID: UUID
    let onCommit: () -> Void
    let onCancel: () -> Void
    /// Tab: completes a `#tag` suggestion. Returns false to let Tab do its usual job.
    var onTab: () -> Bool = { false }

    var body: some View {
        HStack(spacing: Tokens.space1 + 2) {
            Color.clear.frame(width: Tokens.disclosureWidth)
            Image(systemName: "circle.dashed")
                .font(.system(size: Tokens.checkboxSize))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            TextField("New task", text: $text)
                .textFieldStyle(.plain)
                .focused(focus, equals: .draft(draftID))
                .onSubmit(onCommit)
                .onExitCommand(perform: onCancel)
                .onKeyPress(.tab) { onTab() ? .handled : .ignored }
        }
        .padding(.leading, Tokens.rowLeading + Tokens.inset(forDepth: depth))
        .padding(.trailing, Tokens.space3)
        .frame(minHeight: theme.rowHeight)
    }
}
