import SwiftUI

/// Inline notes editor under a row. Saves on Done and when it goes away.
struct NotesEditor: View {
    let notes: String
    let onCommit: (String) -> Void
    let onDone: () -> Void

    @State private var text = ""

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
                .accessibilityLabel(Text("Notes"))
            Button("Done") {
                onCommit(text)
                onDone()
            }
            .controlSize(.small)
        }
        .padding(.horizontal, Tokens.space3)
        .padding(.vertical, Tokens.space1)
        .onAppear { text = notes }
        .onDisappear { onCommit(text) }
    }
}
