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

The test scheme runs in English (`language: en`, `region: US` in `project.yml`), so text assertions hold on any Mac. After changing user-visible text run `scripts/sync-strings.sh` and commit the catalog; CI runs it on the test build and fails on any difference. `LocalizationCatalogTests` fails until every new or changed string has all 18 languages with the same placeholders and the plural forms each needs.

Language renders: `xcodebuild … test -only-testing:TrellisTests/LocalizedRenderTests -testLanguage de` (and `ja`) writes `localized-*-‹lang›.png` to `$TMPDIR/TrellisRenders/`; check them by eye for clipped or overlapping text.

## Manual lifecycle checklist

Results are recorded in [ADR 0005](decisions/0005-menu-bar-lifecycle.md) and, since the move to an AppKit status item, [ADR 0010](decisions/0010-appkit-status-item.md).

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
| ML-13 | Right-click a subtask → Category → Work; right-click its parent → Category → Ideas | Each row shows its own dot in the right-hand column; switch Settings → General → Category colour to Checkbox colour and Bar at the left and each row shows its own colour that way; the child keeps Work |
| ML-14 | Right-click → Priority → each level; open notes (⌘I) and change priority and category from the bar under the notes box | Mark changes (↓, –, orange !, red !!); None shows nothing; the notes box stays open; VoiceOver reads "High priority" |
| ML-15 | ⌘, → Categories: press + twice, rename one to "work" (case clash), drag to reorder, change color and icon | Second add is "New category 2"; the clash shows the error and the name reverts; order, dots and icons update in the popover at once |
| ML-16 | Delete a category used by 3 tasks (one hidden, one completed): select it, press −, confirm; open the popover; ⌘Z | Dialog says "3 tasks will become uncategorized."; dots disappear; ⌘Z restores the category and the dots |
| ML-17 | Hover a task without a date, click the calendar button, press Tomorrow; select another task, ⌘D, turn on Add time, pick 17:00, click outside; reopen, change the day and press Escape; reopen and press Remove date; ⌘Z | The button appears only on hover/selection; labels read "Tomorrow" and "Today 17:00" (or the weekday); Escape leaves the date unchanged; Remove date clears it; ⌘Z brings it back |
| ML-18 | Give one task today's date and one yesterday's; complete one; change Settings → General → Menu bar count to each option | The count next to the icon shows 2, then 1 after completing; "All open tasks" counts all open tasks; Off and a count of 0 show no number |
| ML-19 | With Reminder 1 = At due time and Reminder 2 = 5 minutes before, set a subtask due in 3 minutes; wait; repeat with titles off | One notification at the due minute (the 5-minute one was already past, so it is skipped), with the chosen sound and the parent breadcrumb; with titles off it says "A task is due" and no breadcrumb |
| ML-20 | Fresh install (or `tccutil reset All app.trellis.Trellis`): set the first due date | macOS asks for notification permission once; refusing still keeps dates; Settings → Notifications shows "Not allowed" with Open System Settings |
| ML-21 | From a delivered reminder: press Snooze 10 min; later press Mark done; click the body of another | Snooze re-notifies 10 minutes later; Mark done completes the task (⌘Z undoes); clicking opens the popover with the task selected and its parents expanded |
| ML-22 | Settings → Notifications: play each sound | Default beeps; Chime, Pluck and Bell play the bundled sounds |
| ML-23 | Pin a root task and a level-3 subtask (context menu, then the button under the notes box); collapse and reopen the Pinned section; quit and relaunch; click the pinned subtask; ⌘Z | Both appear under "Pinned", oldest pin first, the subtask with its path; collapse state survives relaunch; clicking expands its parents and selects it in the list; ⌘Z unpins |
| ML-24 | Select a subtask, then hide its parent from the context menu while the subtask's notes are open with typed text | Notes text is saved; the branch leaves the list and the Pinned section; selection moves to the next row; the footer shows "Hidden (1)"; the menu bar count and any reminders for the branch go away; ⌘Z brings it all back |
| ML-25 | Footer "Hidden (N)": Restore one task; Delete… a hidden parent (confirm); press Escape; open it again and press ⌘N | Restored task returns in place (a subtask hidden on its own stays hidden); delete asks for confirmation and ⌘Z restores it; Escape returns to the list; ⌘N leaves the area with a new task draft |
| ML-26 | VoiceOver on the Pinned section and the Hidden tasks area | Header reads "Pinned, N tasks" with its state; pinned rows read title, completion, path and due date; Restore and the "More actions for ‹title›" menu are announced |
| ML-27 | ⌘F, type part of a note or a category name; ↓ ↓ Return; reopen search, type, Escape, Escape, Escape | Matching tasks appear with their paths and a count; Return shows the highlighted task selected in the list with parents expanded; Escapes clear the query, return focus to the list, then close the popover |
| ML-28 | Sort by Title; select a task; Tab; drag a row | Hint "Switch to Custom order to rearrange" appears and nothing moves; drag shows the not-allowed cursor; choosing Custom order removes the hint and Tab indents |
| ML-29 | Pick the Work chip, Priority "High and above", Show "Open tasks"; quit and relaunch; Clear filters | Only matching tasks with dimmed parents (whose checkbox, priority and category can't be changed); filters survive relaunch; ⌘N with Work selected creates a Work task that stays visible |
| ML-30 | Give a task a date of yesterday and one of today; click the header's "2 due" chip; click it again | The list shows just those two (with dimmed parents); the chip fills; clicking again shows everything |
| ML-31 | Settings → General: switch Appearance to Dark, Light, System; quit and relaunch; turn on Open at login, log out and in; turn it off | The popover and Settings follow at once and after relaunch; on a build macOS asks about, the approval row and Open Login Items appear; Trellis starts at login only while the switch is on |
| ML-32 | Completed tasks: Hide; tick a subtask of an open task, then tick the top-level task; click "N completed", then "Hide completed"; close and reopen the popover | The ticked subtask stays in place, struck through; ticking the top-level task keeps the branch briefly, then it leaves (with Pinned) and the selection moves on; the footer count reveals them in place and hides them again; reopening hides them |
| ML-33 | Settings → Default sort: Priority; relaunch; change the sort in the popover; relaunch. Open Shortcuts and About | Each launch starts in Priority order; the popover change lasts until quit; Shortcuts lists the keys; About shows the version (selectable) and licence |
| ML-34 | Expand and collapse a parent, add and delete a task, hide one and ⌘Z; then turn on System Settings → Accessibility → Display → Reduce motion and repeat; with Completed tasks = Hide, complete a task | Rows fade while others slide (the hierarchy guides keep up, no jumping or stray lines); with Reduce motion they change at once; in Hide mode the completed row stays struck through briefly, then leaves and the selection moves on |
| ML-35 | Turn on Accessibility → Display → Increase contrast; open the popover in light and dark | Guides are clearly visible; the green growth line is thicker |
| ML-36 | VoiceOver on: move to a task row, open the Actions rotor (VO+⌘+Space); run Pin and Delete; check the footer buttons, search field and filter chips | Actions list the row's commands and they work; footer buttons, the search field and chips are announced with their names and selected state |
| ML-37 | Set Appearance Dark and a non-default sound, then Settings → Data → Back up…; on another Mac (or a new user account) open Trellis, Import backup…, tick "Also restore settings from this backup", choose Replace my tasks; ⌘Z; import again with Replace and the box unticked | Every task, category, note, date, pin and hidden task arrives exactly; with the box ticked Appearance turns Dark at once and Settings → Notifications shows the sound, unticked the settings stay as they were; a "Before import …" file appears in the Backups folder (Show Backups folder in Finder) and the message names it; ⌘Z brings the previous tasks back |
| ML-38 | Import the same backup twice with Add to my tasks; import a .json that isn't a backup; Cancel an import | The second time the dialog warns about copies, and imported tasks appear after yours with categories merged by name; the wrong file shows "This file isn't a Trellis backup Trellis can read."; Cancel changes nothing |
| ML-39 | Export as Markdown…; open the file in a Markdown editor | Nested checklist in your custom order with ✓ for completed tasks, priority, category, due dates and notes |
| ML-40 | Export as CSV…; open it in Numbers or Excel; include a task with a comma, quotes and a multi-line note | One row per task with the path, columns as in the header; the tricky task stays in one row with its note intact |
| ML-41 | Reset with `defaults delete app.trellis.Trellis walkthroughSeen`, relaunch, open the popover; step through with Next and Back; close and reopen the popover midway; finish with Done; relaunch; then gear menu → Show walkthrough | Welcome card appears above the list with 5 dots; the step is kept when reopening; after Done it doesn't return on relaunch; Show walkthrough starts again at Welcome; the popover never grows past its usual height |
| ML-42 | Release build: launch, note Trellis in Activity Monitor (Memory); open and close the popover; open Settings, visit every tab (open a category's symbol picker), type a new category name, close Settings with the name unsubmitted; reopen Settings | About 15 MB after launch and under 30 MB after the popover; memory drops back after Settings closes instead of staying up; the typed category name was saved; reopened Settings shows every tab normally, never blank |
| ML-43 | Quick category: in each Category colour style, hover a row and click its dot / empty circle, pick a category; select a task, press ⌥1 then ⌥0; rename a task and press ⌥2 while typing; add a task typing "Buy milk #wo", press Tab, then Return; add "Learn C#" and "Fix #1" | The menu opens from the dot in every style and sets the category (subtasks follow); ⌥1 sets the first category, ⌥0 clears; ⌥2 types ™ in the title; a Work chip shows under the row, Tab completes "#Work ", the task is "Buy milk" in Work; "Learn C#" and "Fix #1" keep their text and get no category |
| ML-44 | Languages: in System Settings → General → Language & Region → Applications set Trellis to German, then Japanese, then Sinhala (relaunch each time); walk the popover (add a task with a due date, open filters, delete a task with subtasks), let a reminder fire, visit every Settings tab, Show walkthrough; in About click Help translate Trellis | Every text is in the chosen language (task data stays as typed), nothing is cut off or overlaps in the 360 pt popover, plural counts read naturally, dates use the language's format; the link opens docs/TRANSLATING.md on GitHub in the browser |
| ML-45 | Settings → General: pick each Accent colour with the popover open, in light and dark; pick Compact, Standard and Roomy | Selection, checked boxes, the All chip, gear and New task take the colour (System: the Mac's accent with green progress); progress and lattice growth match; rows get shorter or taller at once with text, dots and dates still centred; Settings controls keep the Mac's accent |
| ML-46 | Settings → General → Open Trellis: click, press ⌃⌥T; switch to another app and press ⌃⌥T twice; record a combination another app uses; press Escape, then Delete, while recording; quit and relaunch | The popover opens with the list focused, then closes; a refused combination shows "… is used by another app" and ⌃⌥T keeps working; Escape keeps ⌃⌥T; Delete removes it and the key does nothing; after relaunch a saved shortcut works without opening Settings; no permission prompt appears |

## Render snapshots

`RenderSnapshotTests` and `PopoverRenderTests` write PNGs of components in light and dark to `$TMPDIR/TrellisRenders/` for visual review. They are not pixel comparisons. `ImageRenderer` cannot draw AppKit-backed controls (text fields, scroll views, menus, buttons), which appear as yellow placeholders or blank areas; check those in the running app.

`WindowCaptureTests` hosts the real popover in an offscreen window and renders its layer tree, so text, scroll views and the lattice appear as in the app (`window-*.png` in the same folder). `test_capture_popoverLoadingAfterShown` reproduces launch order (popover built before data loads), which once left the lattice drawn from stale row frames.

## Important scenarios

See the "Tests" entry of each contract in [BEHAVIOR_CONTRACTS.md](BEHAVIOR_CONTRACTS.md) for the full mapping.
