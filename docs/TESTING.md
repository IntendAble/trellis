# Testing

## Strategy

| Layer | Target | What it covers | How it runs |
|---|---|---|---|
| Domain (unit) | `TrellisDomainTests` | Every rule in [BEHAVIOR_CONTRACTS.md](BEHAVIOR_CONTRACTS.md): creation, hierarchy, depth, cycles, ordering, delete/restore, completion, progress, categories, priority, pinning, hiding, queries, search, repair, change sets | `swift test` (fast, no app host) |
| Persistence (integration) | `TrellisPersistenceTests` | Record mapping, in-memory and on-disk stores, transactions, relaunch survival, schema version | `swift test` |
| Store and app | `TrellisTests` (hosted) | `TaskStore` pipeline, seeding, recovery after write failure, undo/redo, bootstrap failure | `xcodebuild test` |
| Lifecycle and UI | manual checklist below | Menu bar behavior, focus, Settings activation, appearance | by hand before each milestone merge |

The domain carries the bulk of the tests. UI tests are not relied on for rules.

## Conventions

- XCTest only.
- Test names: `test_<behavior>_<condition>_<expectation>` (shorter forms allowed when unambiguous). Names are referenced from the behavior contracts, so renaming a test means updating the contract.
- Time is injected (`now:` parameters, a fixed `Date(timeIntervalSince1970: 1_800_000_000)` in tests); no test depends on the clock.
- Persistence tests that touch disk use a unique temporary directory and remove it in `tearDown`.
- Write tests first for domain and store code.

## Commands

```sh
swift test --package-path Packages/TrellisCore
xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test
```

Success means `swift test` reports no failures and `xcodebuild` ends with `** TEST SUCCEEDED **`.

## Manual lifecycle checklist

Results are recorded in [ADR 0005](decisions/0005-menu-bar-lifecycle.md).

Run on the latest macOS available, and on macOS 14 when a machine is available.

| ID | Check | Pass when |
|---|---|---|
| ML-1 | Launch the app | Icon appears in the menu bar; no Dock icon; not listed in Cmd+Tab |
| ML-2 | Click the icon, then click it again; open and click elsewhere | Popover opens; closes on second click and on outside click |
| ML-3 | Open the popover | Keyboard focus is inside the popover (typing reaches it) |
| ML-4 | Press Escape with nothing being edited | Popover closes |
| ML-5 | Press Cmd+, or click the settings button while another app is frontmost | Settings window opens in front of other apps |
| ML-6 | Scroll and select a row, close, reopen | Scroll position and selection are intact |
| ML-7 | Press Cmd+N, Cmd+F, Cmd+Z in the popover | Each shortcut reaches the popover's handler |
| ML-8 | Switch system appearance light ↔ dark with the popover open | Colors update immediately |
| ML-9 | Keyboard only: ⌘N, type "A", Return, type "B", Return, Escape; select B with ↓, press Tab; press Space; press ⌘Z | A and B are created; B moves under A; B is completed and A's guide/ring shows 1 of 1; ⌘Z undoes the completion |
| ML-10 | Delete a task with subtasks (⌫, ⌘⌫ or context menu "Delete…"); press Cancel; delete again and press Delete; press ⌘Z | The inline bar shows the subtask count; Cancel keeps everything; Delete removes the branch; ⌘Z brings it back |
| ML-11 | Make a change, choose "Quit Trellis" from the header menu (or ⌘Q), relaunch | The app exits; after relaunch the change is there |
| ML-12 | Drag a root task between two others; drag a task right, under a row; drag a parent onto its own child; drag a 3-level branch under a level-2 row | Reorders; nests under the row; no insertion line and nothing happens; no insertion line and nothing happens |
| ML-13 | Right-click a subtask → Category → Work; right-click its parent → Category → Ideas | Each row shows its own dot right after the title; the child keeps Work |
| ML-14 | Right-click → Priority → each level; open notes (⌘I) and change priority and category from the bar under the notes box | Mark changes (↓, –, orange !, red !!); None shows nothing; the notes box stays open; VoiceOver reads "High priority" |
| ML-15 | ⌘, → Categories: press + twice, rename one to "work" (case clash), drag to reorder, change color and icon | Second add is "New category 2"; the clash shows the error and the name reverts; order, dots and icons update in the popover at once |
| ML-16 | Delete a category used by 3 tasks (one hidden, one completed): select it, press −, confirm; open the popover; ⌘Z | Dialog says "3 tasks will become uncategorized."; dots disappear; ⌘Z restores the category and the dots |

## Render snapshots

`RenderSnapshotTests` and `PopoverRenderTests` write PNGs of components in light and dark to `$TMPDIR/TrellisRenders/` for visual review. They are not pixel comparisons. `ImageRenderer` cannot draw AppKit-backed controls (text fields, scroll views, menus, buttons), which appear as yellow placeholders or blank areas; check those in the running app.

`WindowCaptureTests` hosts the real popover in an offscreen window and renders its layer tree, so text, scroll views and the lattice appear as in the app (`window-*.png` in the same folder). `test_capture_popoverLoadingAfterShown` reproduces launch order (popover built before data loads), which once left the lattice drawn from stale row frames.

## Important scenarios

See the "Tests" entry of each contract in [BEHAVIOR_CONTRACTS.md](BEHAVIOR_CONTRACTS.md) for the full mapping.
