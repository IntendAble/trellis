import SwiftUI
import TrellisDomain

/// Picks a task's due date. The change is applied once, when the popover closes (one undo step).
struct DuePopover: View {
    let calendar: Calendar
    let now: Date
    let hasDate: Bool
    /// Called once on close: nil = nothing changed, `.some(nil)` = remove the date.
    let onDone: (DueDate??) -> Void
    let dismiss: () -> Void

    @State private var draft: DueDraft
    @State private var touched = false
    @State private var removed = false
    /// Escape closes without changing the date.
    @State private var cancelled = false

    init(initial: DueDraft, calendar: Calendar, now: Date, hasDate: Bool,
         onDone: @escaping (DueDate??) -> Void, dismiss: @escaping () -> Void) {
        self.calendar = calendar
        self.now = now
        self.hasDate = hasDate
        self.onDone = onDone
        self.dismiss = dismiss
        _draft = State(initialValue: initial)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.space2) {
            HStack(spacing: Tokens.space2) {
                quickButton("Today", days: 0)
                quickButton("Tomorrow", days: 1)
                quickButton("Next week", days: 7)
            }
            DatePicker("Date", selection: dayBinding, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            Toggle("Add time", isOn: Binding(get: { draft.hasTime }, set: { draft.hasTime = $0; touched = true }))
                .toggleStyle(.switch)
                .controlSize(.small)
            if draft.hasTime {
                DatePicker("Time", selection: Binding(get: { draft.date }, set: { draft.date = $0; touched = true }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
            }
            HStack {
                if hasDate {
                    Button("Remove date", role: .destructive) {
                        removed = true
                        dismiss()
                    }
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(Tokens.space3)
        .frame(width: 260)
        .environment(\.calendar, calendar)
        // Escape reaches a key equivalent whatever has focus (onExitCommand alone needs a focused control).
        .background {
            Button("Cancel") {
                cancelled = true
                dismiss()
            }
            .keyboardShortcut(.cancelAction)
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        }
        .onExitCommand {
            cancelled = true
            dismiss()
        }
        .onDisappear {
            if cancelled {
                onDone(nil)
            } else if removed {
                onDone(.some(nil))
            } else if touched {
                onDone(.some(draft.dueDate(calendar: calendar)))
            } else {
                onDone(nil)
            }
        }
    }

    private var dayBinding: Binding<Date> {
        Binding(get: { draft.date }, set: { draft.setDay($0, calendar: calendar); touched = true })
    }

    private func quickButton(_ title: LocalizedStringKey, days: Int) -> some View {
        Button(title) {
            let day = calendar.date(byAdding: .day, value: days, to: now) ?? now
            draft.setDay(day, calendar: calendar)
            touched = true
            dismiss()
        }
        .controlSize(.small)
    }
}
