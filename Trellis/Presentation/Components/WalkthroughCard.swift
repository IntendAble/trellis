import SwiftUI

/// One card of the first-start walkthrough (BC-HELP-1), at the top of the list area.
struct WalkthroughCard: View {
    @Environment(\.theme) private var theme
    let model: WalkthroughModel

    var body: some View {
        if let step = model.step {
            let total = WalkthroughModel.Step.allCases.count
            VStack(alignment: .leading, spacing: Tokens.space2) {
                HStack(alignment: .firstTextBaseline, spacing: Tokens.space2) {
                    Image(systemName: step.symbol)
                        .foregroundStyle(theme.growth)
                        .frame(width: 18)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(step.title)
                            .font(.callout.weight(.semibold))
                        Text(step.message)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                HStack(spacing: Tokens.space2) {
                    StepDots(current: model.position, total: total)
                        .padding(.leading, 18 + Tokens.space2)
                    Spacer(minLength: 0)
                    if !model.isLastStep {
                        Button("Skip") { model.skip() }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                    }
                    if model.position > 1 {
                        Button("Back") { model.back() }
                            .controlSize(.small)
                    }
                    Button(model.isLastStep ? "Done" : "Next") { model.next() }
                        .controlSize(.small)
                        .buttonStyle(.borderedProminent)
                }
            }
            .padding(Tokens.space3)
            .background(theme.growth.opacity(0.08), in: RoundedRectangle(cornerRadius: Tokens.selectionRadius + 2))
            .padding(.horizontal, Tokens.space2)
            .padding(.vertical, Tokens.space2)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text("Walkthrough, step \(model.position) of \(total)"))
        }
    }
}

/// Small progress dots; the current step is filled.
private struct StepDots: View {
    @Environment(\.theme) private var theme
    let current: Int
    let total: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(1...total, id: \.self) { index in
                Circle()
                    .fill(index == current ? theme.growth : Color.lattice)
                    .frame(width: 5, height: 5)
            }
        }
        .accessibilityHidden(true)
    }
}

extension WalkthroughModel.Step {
    var symbol: String {
        switch self {
        case .welcome: "leaf"
        case .addTasks: "plus.circle"
        case .organise: "contextualmenu.and.cursorarrow"
        case .find: "magnifyingglass"
        case .keepSafe: "externaldrive"
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .welcome: "Welcome to Trellis"
        case .addTasks: "Add tasks"
        case .organise: "Organise"
        case .find: "Find things"
        case .keepSafe: "Keep a copy"
        }
    }

    var message: LocalizedStringKey {
        switch self {
        case .welcome:
            "A little structure for everything on your mind. Your tasks stay on this Mac; nothing goes online."
        case .addTasks:
            "Press ⌘N for a new task and Return for the next one. ⇧⌘N adds a subtask; Tab indents a task under the one above, up to four levels."
        case .organise:
            "Right-click a task to set its priority, category or due date (⌘D), or to pin or hide it. For a category, click its dot, press ⌥1–⌥9, or type #Work in the title."
        case .find:
            "⌘F searches every task. The filter bar narrows the list by category, priority or completion; \u{201C}N due\u{201D} shows what's due today."
        case .keepSafe:
            "Back up your tasks in Settings → Data. Press Escape to close Trellis; it stays in the menu bar."
        }
    }
}
