# Product requirements

Trellis — *A little structure for everything on your mind.*

Source design: [superpowers/specs/2026-11-19-trellis-design.md](superpowers/specs/2026-11-19-trellis-design.md). Detailed behavior for every requirement lives in [BEHAVIOR_CONTRACTS.md](BEHAVIOR_CONTRACTS.md); when this document and the contracts disagree, the contracts win and this document is fixed.

## Product summary

A lightweight, native macOS task manager that lives entirely in the menu bar. One click opens a compact popover with a hierarchical task list. No main window, no Dock icon, no account, no network. Data stays on the Mac.

**Primary user:** someone working on a Mac who wants to capture and organize tasks without leaving what they are doing.

**Principles:** native macOS feel; minimal and distraction-free; instant access; local-first; hierarchical organization; privacy-conscious; maintainable and tested; documented open source.

## Functional requirements

### App and menu bar (APP)

- **FR-APP-1** A Trellis icon (monochrome template image) appears in the menu bar.
- **FR-APP-2** Clicking the icon opens a popover (~360 pt wide, up to ~560 pt tall, scrolling beyond).
- **FR-APP-3** No Dock icon and no entry in the application switcher during normal operation.
- **FR-APP-4** No conventional main window. Settings opens as a standard macOS Settings window in front of other apps.
- **FR-APP-5** Dismissing and reopening the popover keeps state (selection, expansion, scroll, undo history).
- **FR-APP-6** If the task store cannot be opened at launch, the popover explains the problem, shows the file location, and offers "Show in Finder" and "Quit Trellis". Trellis never deletes or recreates the store automatically.
- **FR-APP-7** On first start a short walkthrough (five cards at the top of the popover, Skip / Back / Next) shows how to add, organise, find and back up tasks; it can be shown again from the gear menu (BC-HELP-1).

### Tasks (TASK)

- **FR-TASK-1** Create a task with a title. Titles are trimmed and internal whitespace (including newlines) collapses to single spaces; an empty title creates nothing.
- **FR-TASK-2** Edit a task's title inline and its notes in an inline editor.
- **FR-TASK-3** Delete a task. A task with subtasks asks for confirmation naming the subtask count, then deletes the whole branch.
- **FR-TASK-4** Undo and redo every task and category change (Cmd+Z / Cmd+Shift+Z), up to 50 steps, kept until quit.

### Hierarchy (HIER)

- **FR-HIER-1** Tasks nest up to four levels (root = level 1). A fifth level is never allowed.
- **FR-HIER-2** Add subtasks, expand and collapse branches.
- **FR-HIER-3** Reorder, indent, outdent, and drag tasks, in Custom order with no filter or search active.
- **FR-HIER-4** Moves never create cycles, never exceed four levels, and always preserve task identity and fields.

### Completion and progress (DONE, PROG)

- **FR-DONE-1** Every task has its own completion state. Completing or reopening a task never changes its parent or children.
- **FR-DONE-2** Setting "Completed tasks": *Show in place* (default; struck through and dimmed) or *Hide* (removed from lists once their whole top-level task is done, except when they still have open subtasks; a footer "N completed" reveals them until the popover closes).
- **FR-PROG-1** A task with subtasks shows progress = completed descendants ÷ all descendants, at every level, including hidden ones. A task without subtasks shows no progress indicator.

### Categories (CAT)

- **FR-CAT-1** Categories have a name (unique, case-insensitive), SF Symbol, color and order.
- **FR-CAT-2** Defaults on first launch only: Personal, Work, Projects, Learning, Ideas.
- **FR-CAT-3** Create, rename, change icon and color, reorder, delete categories.
- **FR-CAT-4** Deleting a category never deletes tasks; assignments are cleared after a confirmation stating how many tasks are affected.
- **FR-CAT-5** Each task, nested or not, has an optional category. Setting a task's category sets it on all its subtasks too, and a new subtask starts with its parent's category (user request, 2026-12-07); a subtask can then be given a different one. Besides the context menu and details bar, a category can be set by clicking the row's dot, with ⌥1…⌥9 / ⌥0, or by typing #Name in a title (user request, 2026-12-08).

### Priority (PRI)

- **FR-PRI-1** Levels None (default), Low, Medium, High, Urgent.
- **FR-PRI-2** Assign, filter (minimum level) and sort (Urgent → None) by priority. Indicators only for Low and above.

### Pinning (PIN)

- **FR-PIN-1** Pin and unpin any task. Pinned tasks appear in a section at the top, in pin order, with a breadcrumb for nested tasks, and also stay in their normal place.
- **FR-PIN-2** The pinned section shows the same task records; no duplicates. Filters do not apply to it.

### Hiding (HIDE)

- **FR-HIDE-1** Hide any task. Hiding a task hides its whole branch from the list, pinned section and search.
- **FR-HIDE-2** A Hidden area lists hidden tasks with Restore and Delete actions. Restoring a parent does not unhide a subtask that was hidden on its own.

### Search, filter, sort (FIND)

- **FR-FIND-1** Search titles, notes and category names, ignoring case and accents. Results show breadcrumbs. Hidden tasks are excluded except when searching inside the Hidden area.
- **FR-FIND-2** Filter by category (one, All, Uncategorized), minimum priority, and completion (Any / Open / Completed). Filters combine and are remembered between launches. Ancestors of matching tasks are shown dimmed as context.
- **FR-FIND-3** Sort by Custom (default), Priority, Created, Updated, Alphabetical. Sorting applies within each group of siblings; the hierarchy is never flattened.

### Keyboard (KEY)

- **FR-KEY-1** Shortcuts per design spec §9 (Cmd+N, Cmd+Shift+N, Cmd+F, Return, Tab/Shift+Tab, Space, arrows, Cmd+Z/Cmd+Shift+Z, Delete, Escape, Cmd+,). Tab, Space and Delete act on the selected row only when no text field has focus.

### Settings (SET)

- **FR-SET-1** General: Appearance (System/Light/Dark), Completed tasks (Show in place/Hide), Launch at Login, Default sort.
- **FR-SET-2** Categories management, keyboard shortcut reference, About (version, license, "Help translate Trellis" link to the contributor guide).

### Languages (I18N)

- **FR-I18N-1** The interface is available in English, German, French, Spanish, Italian, Portuguese (Brazil), Japanese, Korean, Chinese (Simplified, Traditional), Dutch, Russian, Polish, Turkish, Swedish, Ukrainian, Hindi, Sinhala and Tamil, following the Mac's (or Trellis's own) language setting.
- **FR-I18N-2** Anyone fluent can improve a translation without Swift, through an issue form or an edit to the string catalog (`docs/TRANSLATING.md`). Drafted translations are marked as needing review until a native speaker approves them.
- **FR-SET-3** No setting exists without a working feature behind it.

## Non-functional requirements

- **NFR-1** Popover opens in under 100 ms with 1,000 tasks on Apple silicon.
- **NFR-2** No network access of any kind; no telemetry.
- **NFR-3** All data is stored locally in the user's Application Support folder.
- **NFR-4** Full light and dark mode support using semantic system colors.
- **NFR-5** Every interactive element has an accessibility label; the list is fully keyboard navigable.
- **NFR-6** macOS 14 Sonoma or later.
- **NFR-7** No third-party runtime dependencies.
- **NFR-8** No data loss: deletes are explicit and confirmed where they remove more than one task; storage repairs and migrations never drop records.
- **NFR-9** Logs never contain task titles, notes or category names.
- **NFR-10** Small memory footprint: about 15 MB idle after launch and under 30 MB after using the popover (release build, measured 2026-12-06); closing Settings releases its views.
- **NFR-10** Swift 6 strict concurrency, zero compiler warnings.

## Out of scope for the MVP

Protected/private tasks (see [ADR 0006](decisions/0006-protected-tasks-deferred.md)); iCloud/CloudKit and any sync; accounts or authentication; backends or remote APIs; App Store distribution and notarization; payments; collaboration; AI features; widgets; import/export. See [ROADMAP.md](ROADMAP.md). Due dates and local reminders were added to the MVP on 2026-12-04 ([ADR 0007](decisions/0007-local-reminders.md)). Downloadable Apple silicon and Intel disk images (ad-hoc signed, not notarized) built from version tags were added on 2026-12-11 ([ADR 0009](decisions/0009-binary-releases.md)).
