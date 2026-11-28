import SwiftUI

/// Inline notes editor under a row. Grows with its text (up to six lines). The text lives in the model,
/// which saves it when the editor closes: Escape, ⌘I, the row's notes button, a click elsewhere, or quitting.
struct NotesEditor: View {
    @Binding var text: String
    let focus: FocusState<TaskListModel.FocusTarget?>.Binding
    let taskID: UUID
    let onClose: () -> Void

    /// Lines to show: explicit line breaks plus a rough allowance for wrapping, clamped to 1...6.
    private var visibleLines: Int {
        let wrapWidth = 44
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
            .reduce(0) { $0 + max(1, ($1.count + wrapWidth - 1) / wrapWidth) }
        return min(max(lines, 1), 6)
    }

    var body: some View {
        TextEditor(text: $text)
            .font(.callout)
            .scrollContentBackground(.hidden)
            .scrollIndicators(visibleLines >= 6 ? .automatic : .never)
            .padding(.horizontal, Tokens.space1)
            .padding(.vertical, Tokens.space1 + 1)
            .frame(height: CGFloat(visibleLines) * 17 + 12)
            .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: Tokens.fieldRadius))
            .overlay(RoundedRectangle(cornerRadius: Tokens.fieldRadius).strokeBorder(Color.lattice))
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text("Notes")
                        .font(.callout)
                        .foregroundStyle(.tertiary)
                        .padding(.leading, Tokens.space2 + 1)
                        .padding(.top, Tokens.space1 + 1)
                        .allowsHitTesting(false)
                }
            }
            .focused(focus, equals: .notes(taskID))
            // NSTextView maps Escape to word completion; handle it first so Escape closes the notes.
            .onKeyPress(.escape) {
                onClose()
                return .handled
            }
            .animation(.snappy(duration: 0.15), value: visibleLines)
            .accessibilityLabel(Text("Notes"))
            .padding(.trailing, Tokens.space3)
            .padding(.vertical, Tokens.space1)
    }
}
