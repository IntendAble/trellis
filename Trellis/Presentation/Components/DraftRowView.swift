import SwiftUI

/// The row being typed for a new task. Return creates it; Escape cancels.
struct DraftRowView: View {
    let depth: Int
    @Binding var text: String
    let onCommit: () -> Void
    let onCancel: () -> Void

    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: Tokens.space1 + 2) {
            Color.clear.frame(width: Tokens.disclosureWidth)
            Image(systemName: "circle.dashed")
                .font(.system(size: Tokens.checkboxSize))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
            TextField("New task", text: $text)
                .textFieldStyle(.plain)
                .focused($focused)
                .onSubmit(onCommit)
                .onExitCommand(perform: onCancel)
        }
        .padding(.leading, Tokens.rowLeading + Tokens.inset(forDepth: depth))
        .padding(.trailing, Tokens.space3)
        .frame(minHeight: Tokens.rowHeight)
        .onAppear { focused = true }
    }
}
