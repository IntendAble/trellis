import SwiftUI
import TrellisDomain

/// The outline: rows, draft row, inline notes, lattice guides, keyboard control.
struct TaskListView: View {
    @Bindable var model: TaskListModel
    let maxHeight: CGFloat

    @FocusState private var listFocused: Bool
    @State private var rowFrames: [Int: CGRect] = [:]
    @State private var contentHeight: CGFloat = Tokens.rowHeight

    var body: some View {
        let rows = model.rows
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        if model.draftRowIndex == index { draftRow }
                        rowView(row, index: index)
                            .id(row.id)
                        if model.notesEditorID == row.id, let task = model.store.tree.task(row.id) {
                            NotesEditor(
                                notes: task.notes,
                                onCommit: { model.commitNotes(row.id, $0) },
                                onDone: { model.toggleNotesEditor(row.id) }
                            )
                            .padding(.leading, Tokens.inset(forDepth: row.depth + 1))
                        }
                    }
                    if model.draftRowIndex == rows.count { draftRow }
                }
                .padding(.vertical, Tokens.space1)
                .coordinateSpace(name: ListSpace.name)
                .overlay(alignment: .topLeading) {
                    LatticeOverlay(
                        segments: LatticeLayout.segments(for: rows),
                        rowFrames: rowFrames,
                        rowDepths: rows.map(\.depth)
                    )
                }
                .background {
                    GeometryReader { geometry in
                        Color.clear.preference(key: ContentHeightKey.self, value: geometry.size.height)
                    }
                }
            }
            .frame(height: min(contentHeight, maxHeight))
            .onPreferenceChange(RowFramesKey.self) { frames in
                MainActor.assumeIsolated { rowFrames = frames }
            }
            .onPreferenceChange(ContentHeightKey.self) { height in
                MainActor.assumeIsolated { contentHeight = height }
            }
            .onChange(of: model.selection) { _, selection in
                guard let selection else { return }
                proxy.scrollTo(selection)
            }
        }
        .focusable()
        .focused($listFocused)
        .focusEffectDisabled()
        .onKeyPress(phases: .down, action: handleKeyPress)
        .onChange(of: model.isEditingText) { _, editing in
            if !editing { listFocused = true }
        }
        .onAppear { listFocused = !model.isEditingText }
    }

    // MARK: - Rows

    private func rowView(_ row: VisibleRow, index: Int) -> some View {
        TaskRowView(
            row: row,
            isSelected: model.selection == row.id,
            isEditing: model.editingTitleID == row.id,
            onToggle: { model.toggleCompleted(row.id) },
            onCommitTitle: { model.commitTitle(row.id, $0) },
            onCancelEdit: { model.cancelEditingTitle() },
            onDisclosure: { model.toggleExpanded(row.id) }
        )
        .background {
            GeometryReader { geometry in
                Color.clear.preference(key: RowFramesKey.self, value: [index: geometry.frame(in: .named(ListSpace.name))])
            }
        }
        .gesture(
            TapGesture(count: 2).onEnded { model.beginEditingTitle(row.id) }
                .exclusively(before: TapGesture().onEnded {
                    guard !row.isContextOnly else { return }
                    model.select(row.id)
                    listFocused = true
                })
        )
        .contextMenu { contextMenu(for: row) }
    }

    @ViewBuilder
    private var draftRow: some View {
        if let draft = model.draft {
            DraftRowView(
                depth: draft.parentID.map { model.store.tree.depth(of: $0) + 1 } ?? 1,
                text: Binding(get: { model.draft?.text ?? "" }, set: { model.updateDraft($0) }),
                onCommit: { model.commitDraft() },
                onCancel: { model.cancelDraft() }
            )
        }
    }

    @ViewBuilder
    private func contextMenu(for row: VisibleRow) -> some View {
        Button("Add subtask") { model.beginSubtaskDraft(under: row.id) }
            .disabled(!model.store.tree.canAddChild(to: row.id))
        Button("Edit") { model.beginEditingTitle(row.id) }
        Button("Notes") { model.toggleNotesEditor(row.id) }
        Divider()
        Button("Indent") { model.indent(row.id) }
            .disabled(!model.canIndent(row.id))
        Button("Outdent") { model.outdent(row.id) }
            .disabled(!model.canOutdent(row.id))
        Divider()
        Button("Delete…", role: .destructive) { model.requestDelete(row.id) }
    }

    // MARK: - Keyboard

    private func handleKeyPress(_ press: KeyPress) -> KeyPress.Result {
        let command: TaskListModel.KeyCommand?
        switch press.key {
        case .upArrow: command = .up
        case .downArrow: command = .down
        case .leftArrow: command = .left
        case .rightArrow: command = .right
        case .space: command = .space
        case .tab: command = press.modifiers.contains(.shift) ? .shiftTab : .tab
        case .return: command = .returnKey
        case .delete, .deleteForward: command = .delete
        case .escape: command = .escape
        default: command = nil
        }
        guard let command else { return .ignored }
        return model.handle(command, textFieldFocused: model.isEditingText) ? .handled : .ignored
    }
}

private enum ListSpace {
    static let name = "TaskList"
}

private struct RowFramesKey: PreferenceKey {
    static let defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct ContentHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}
