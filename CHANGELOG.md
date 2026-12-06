# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Project documentation and MVP design: requirements, architecture, data model, behavior contracts, UI design system, security model, testing strategy, roadmap and decision records.
- Menu bar app shell (no Dock icon) with a Settings window placeholder.
- Task domain rules: four-level hierarchy, moves, indent/outdent, delete and restore of branches, independent completion, progress, categories, priorities, pinning, hiding, filtering, sorting, search and load-time repair. *(Internal — not yet reachable from the UI.)*
- Local storage with SwiftData (schema version 1) and a store with undo/redo and recovery from failed saves. *(Internal.)*
- Error screen when the task data can't be opened; the data file is never modified automatically.
- GitHub Actions CI.
- Task list in the menu bar popover: add tasks and subtasks inline (⌘N, ⌘⇧N), rename, notes, expand and collapse (remembered between launches), complete, progress on parents shown on the hierarchy guides and as a ring on collapsed parents.
- Indent and outdent (Tab, Shift+Tab), reorder and nest by drag and drop, full keyboard navigation.
- Delete with an inline confirmation for tasks with subtasks; undo and redo (⌘Z, ⌘⇧Z).
- Header menu with Settings… and Quit Trellis; quitting waits for any pending save.
- Priorities (Low, Medium, High, Urgent) and categories on any task, set from the context menu or under the notes box; rows show a priority mark and a Finder-style category dot.
- Category colour can show as a dot at the right (default), the checkbox colour, or a bar at the left (Settings → General).
- Due dates (a day, or a day and time) on any task: a label on the row (red when overdue), a calendar button on hover or selection, a date popover (⌘D or "Due date…").
- Pin tasks to a "Pinned" section at the top of the popover (with the path to nested tasks); click one to find it in the list.
- Hide tasks (and their subtasks) from the list; "Hidden (N)" in the footer opens Hidden tasks, with Restore and Delete…. Pin and hide from the context menu or under the notes box.
- Search titles, notes and category names (⌘F); results show the path to each task and open it in the list.
- Filter by category (chips), minimum priority, open/completed, and "Due today and overdue"; filters are remembered. A "N due" chip in the header turns on the Due filter.
- Sort by custom order, priority, due date, date created, date updated or title.
- Settings → General: Appearance (System, Light, Dark), Open at login, Completed tasks (Show in place or Hide, with "N completed" in the popover footer), Default sort. New Shortcuts and About tabs.
- List animation (respects Reduce Motion), Increase Contrast guides, VoiceOver actions on every row; completed tasks pause briefly before leaving in Hide mode; Escape in the date popover cancels.
- Menu bar count of tasks due today or overdue (or all open tasks, or off) in Settings → General.
- Local reminders: up to three per task (at due time to 1 week before), time for date-only tasks, sound (Default or the bundled Chime, Pluck, Bell), titles on or off; Mark done and Snooze 10 min actions; clicking a reminder opens Trellis on the task. Permission is asked the first time a date is set.

### Changed

- Storage schema version 2 adds the due date; existing data migrates automatically (ADR 0007).
- Settings → Categories: add, rename, reorder, color and icon; deleting asks first and leaves tasks uncategorized, with undo.
