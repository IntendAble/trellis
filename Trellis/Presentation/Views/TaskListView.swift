import AppKit
import SwiftUI
import TrellisDomain

/// The outline: an AppKit table of rows (`OutlineTable`, ADR 0011) inside the view that owns keyboard focus and
/// routes key presses to the model.
struct TaskListView: View {
    @Environment(\.theme) private var theme
    @Bindable var model: TaskListModel
    let maxHeight: CGFloat

    /// The list's keyboard focus. Text fields live in hosted rows with their own focus (`HostedRow`).
    @FocusState private var focus: TaskListModel.FocusTarget?
    @State private var contentHeight: CGFloat = Tokens.rowHeight
    /// Where rows draw the category colour (Settings → General). The store's defaults are injected above.
    @AppStorage(SettingsKeys.categoryIndicator) private var categoryStyleRaw = CategoryIndicatorStyle.trailingDot.rawValue

    var body: some View {
        let style = CategoryIndicatorStyle(rawValue: categoryStyleRaw) ?? .trailingDot
        OutlineTable(
            model: model,
            snapshot: OutlineSnapshot.make(model: model, theme: theme, style: style),
            onContentHeight: { height in
                if abs(height - contentHeight) > 0.5 { contentHeight = height }
            }
        )
        .frame(height: min(contentHeight, maxHeight))
        .focusable()
        .focused($focus, equals: .list)
        .focusEffectDisabled()
        .onKeyPress(phases: .down, action: handleKeyPress)
        .onChange(of: model.focusTarget, initial: true) { _, target in
            applyFocus(target)
        }
        .onChange(of: model.listFocusRequest) { _, _ in
            applyFocus(model.focusTarget)
        }
        .onChange(of: focus) { _, newFocus in
            // Focus moved to the list while something was being typed (Tab out): keep the typed text and close
            // the editor, so no editor is left open without focus.
            if newFocus == .list, model.focusTarget != .list { model.commitOpenEditors() }
        }
    }

    // MARK: - Focus

    /// The list takes focus on the next run-loop turn; fields in hosted rows focus themselves (`HostedRow`).
    private func applyFocus(_ target: TaskListModel.FocusTarget) {
        guard target == .list else { return }
        DispatchQueue.main.async {
            // While the search field has focus the list doesn't take it back (it reappears when a search ends).
            if model.isSearchFieldFocused { return }
            if focus != .list { focus = .list }
        }
    }

    // MARK: - Keyboard

    private func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        guard let command = KeyMapping.command(key: press.key, characters: press.characters, modifiers: press.modifiers) else {
            return .ignored
        }
        return model.handle(command, textFieldFocused: focus != .list) ? .handled : .ignored
    }
}
