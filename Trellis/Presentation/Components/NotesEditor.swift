import SwiftUI

/// Inline notes editor under a row. The text lives in the model, which saves it on Done, on focus loss and on quit.
struct NotesEditor: View {
    @Binding var text: String
    let focus: FocusState<TaskListModel.FocusTarget?>.Binding
    let taskID: UUID
    let onDone: () -> Void

    var body: some View {
        VStack(alignment: .trailing, spacing: Tokens.space2) {
            TextEditor(text: $text)
                .font(.callout)
                .scrollContentBackground(.hidden)
                .padding(Tokens.space1)
                .frame(height: 64)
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
                .accessibilityLabel(Text("Notes"))
            Button("Done", action: onDone)
            .controlSize(.small)
        }
        .padding(.horizontal, Tokens.space3)
        .padding(.vertical, Tokens.space1)
    }
}
