import TrellisDomain

/// Everything undo restores.
struct StoreSnapshot: Equatable, Sendable {
    let tree: TaskTree
    let catalog: CategoryCatalog
}

/// Bounded undo/redo stacks of whole-state snapshots (cheap: the state is value types).
struct UndoHistory: Sendable {
    static let limit = 50

    private var undoStack: [StoreSnapshot] = []
    private var redoStack: [StoreSnapshot] = []

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    /// Records the state from before a change. Clears redo.
    mutating func record(_ snapshot: StoreSnapshot) {
        undoStack.append(snapshot)
        if undoStack.count > Self.limit { undoStack.removeFirst(undoStack.count - Self.limit) }
        redoStack.removeAll()
    }

    /// Returns the state to go back to, remembering `current` for redo.
    mutating func undo(current: StoreSnapshot) -> StoreSnapshot? {
        guard let target = undoStack.popLast() else { return nil }
        redoStack.append(current)
        return target
    }

    /// Returns the state to go forward to, remembering `current` for undo.
    mutating func redo(current: StoreSnapshot) -> StoreSnapshot? {
        guard let target = redoStack.popLast() else { return nil }
        undoStack.append(current)
        return target
    }

    mutating func clear() {
        undoStack.removeAll()
        redoStack.removeAll()
    }
}
