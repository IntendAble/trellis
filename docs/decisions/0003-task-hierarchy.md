# 0003. Flat parentID hierarchy, maximum depth 4

- Status: Accepted
- Date: 2026-11-19

## Context

Tasks nest up to four levels. The hierarchy must prevent cycles, enforce the depth limit, preserve identity on moves, and stay consistent after crashes or bad data.

## Decision

- Each task stores an optional `parentID` and a `sortIndex` among its siblings. No SwiftData relationships.
- All hierarchy rules live in the value type `TaskTree` in the domain package; it is the only code that changes `parentID` or `sortIndex`.
- Depth is limited to 4 (root = 1). A move is allowed only if `depth(new parent) + subtreeHeight(task) ≤ 4`.
- Sibling `sortIndex` values are renumbered to `0…n-1` after every structural change.
- Deleting a task with subtasks asks for confirmation with the subtask count, then deletes the branch; undo restores it.
- At launch, a repair pass fixes invariant violations without dropping records.

## Consequences

- Rules are testable without storage or UI.
- Moving a task updates only the moved task plus renumbered siblings.
- Integrity is enforced by app code rather than the database; the repair pass is the safety net.
