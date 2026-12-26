# 0011. Task list: AppKit table with AppKit rows

- Status: Accepted
- Date: 2026-12-27
- Amends: [0001](0001-native-swiftui.md) for the main list only

## Context

With a long list expanded (for example 21 revealed completed tasks under a few parents), scrolling and expanding stalled. A
Time Profiler recording of the release build while the user scrolled (2026-12-26) showed the main thread 85–100% busy for the
whole scroll. Trellis's own logic was under 1 ms per update; the time went to SwiftUI realizing and updating rows in the
`LazyVStack`: each row's buttons (~25%), building rows as they scrolled in with their context menu and VoiceOver actions (~15%),
accessibility updates (~12%) and hover updates as rows slid under a still pointer (~8%). Caching the rows and moving row frames
out of the list's state (same branch) did not help the user's case.

The product owner chose a rewrite on AppKit's table over slimming the SwiftUI rows, and asked for it fast, polish later.

## Decision

`TaskListView` stays the SwiftUI view that owns keyboard focus and key handling. Its rows are an `NSTableView`
(`Presentation/Views/Outline/OutlineTable.swift`) that never becomes first responder:

- Ordinary rows are `TaskCellView`, an AppKit view with manual layout mirroring `TaskRowView` (UI_DESIGN_SYSTEM §5). Cells are
  reused while scrolling; a row is reloaded only when its `TaskCellModel` changes.
- The row being renamed, the draft, `#tag` suggestions and the notes editor stay SwiftUI (`HostedRow`), each in a hosting view
  kept while it is shown. A field in another hosting view can't use the list's `FocusState`, so each hosted row keeps its own and
  focuses itself when the model's focus target is one of its fields.
- The lattice is drawn behind the rows by the table; selection by the row view; the context menu, drag and drop (with the domain's
  `dropTarget` resolver) and the due date popover are AppKit.
- `OutlineSnapshot` (built in `TaskListView.body` from the model) is the table's only input, so SwiftUI's observation still
  drives updates.

## Consequences

- Measured offscreen with 215 expanded rows (debug build): a 30-pt scroll step including redraw averages 3.3 ms.
- Row insert/remove animation, the indented drop line and the drag preview were carried over in a follow-up (2026-12-27):
  the table inserts and removes rows with a fade while the others slide; a move or re-sort reloads at once.
- `TaskRowView` is still used for the row being renamed; `LatticeOverlay` remains only for render snapshot tests.
