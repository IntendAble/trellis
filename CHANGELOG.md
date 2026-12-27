# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [0.2.0] - 2026-12-27

### Added

- Global shortcut: set a key combination in Settings → General → Open Trellis to open or close the popover from any app. No extra permission needed.
- Accent colour: System (the Mac's accent, as before), Green, Blue, Purple, Pink, Orange or Graphite for selection, checkboxes and progress in the popover.
- Row density: Compact, Standard or Roomy rows.
- Backups now include the accent colour and row density.
- The new settings are translated into the same 18 languages as the rest of Trellis. As in 0.1.0, the translations are drafts that still need review by native speakers; Settings → About → Help translate Trellis says how to improve them.

### Changed

- The menu bar item is now an AppKit status item, so the global shortcut and a reminder click open the popover directly. Clicking the icon still opens and closes it.

### Fixed

- Scrolling a long list and expanding a task with many subtasks no longer stall: the list is now an AppKit table whose rows are reused while scrolling (ADR 0011).
- A menu bar test that failed now and then on CI now waits until the popover can really open.
- Clicking a reminder while Trellis isn't running now opens the popover: right after launch, opening it could silently do nothing.

## [0.1.0] - 2026-12-11

First release. Everything below is new. Download the disk image for Apple silicon or Intel from the Releases page, or build from source.

### Highlights

- Trellis speaks 18 more languages: German, French, Spanish, Italian, Portuguese (Brazil), Japanese, Korean, Chinese (Simplified and Traditional), Dutch, Russian, Polish, Turkish, Swedish, Ukrainian, Hindi, Sinhala and Tamil. It follows your Mac's language, or the one you choose for Trellis in System Settings → General → Language & Region. The translations are drafts that still need review by native speakers.
- Settings → About has a "Help translate Trellis" link to a guide for improving translations on GitHub, plus a Translation issue form.
- New installs get their default categories, and Markdown exports their heading and labels, in the app's language. Existing category names don't change.
- Quicker ways to set a category: click a task's colour dot (an empty circle on hover when it has none), press ⌥1…⌥9 (⌥0 for none), or type #Work in a title — matching categories show as you type; Tab completes.
- A short walkthrough on first start (five cards in the popover: adding, organising, finding and backing up tasks). Skip it any time; bring it back from the gear menu.
- Settings → Data (and the popover's gear menu): back up every task and category to a file, export as Markdown or CSV, and import a backup — replacing your tasks (after an automatic backup of them) or adding to them. Either way it's one ⌘Z. Backups also carry your General and Notifications settings; tick "Also restore settings" when importing to apply them.

### Tasks

- Menu bar app with a popover; no Dock icon, not in ⌘Tab. Quitting waits for any pending save.
- Tasks and subtasks up to four levels: add inline (⌘N, ⌘⇧N), rename, notes, expand and collapse (remembered), indent and outdent (Tab, ⇧Tab), reorder and nest by drag and drop, full keyboard control.
- Independent completion with progress on parents (hierarchy guides and a ring on collapsed parents). Completed tasks can stay in place or be hidden (Hide keeps completed subtasks in view until their whole top-level task is done), with "N completed" to show them.
- Setting a task's category also sets it on its subtasks; new subtasks start with their parent's category.
- Delete with an inline confirmation for tasks with subtasks; undo and redo (⌘Z, ⇧⌘Z) for every change.
- Priorities (Low to Urgent) and categories (name, icon, colour, order) on any task; the category colour shows as a dot, the checkbox colour or a bar.
- Due dates (a day, or a day and time) with a date popover (⌘D); a menu bar count of tasks due today and overdue, all open tasks, or off.
- Local reminders: up to three per task, time for date-only tasks, sound, titles on or off; Mark done and Snooze 10 min actions; clicking a reminder opens Trellis on the task.
- Pinned section and Hidden tasks area (Restore, Delete…).
- Search (⌘F) over titles, notes and category names; filters by category, priority, completion and "Due today and overdue" (remembered); sorting by custom order, priority, due date, dates created or updated, or title.

### Settings

- General: Appearance, Open at login, Completed tasks, Default sort, Category colour, Menu bar count. Categories, Notifications, Shortcuts and About tabs.

### Accessibility

- VoiceOver labels and row actions, Reduce Motion and Increase Contrast support.

### Data and safety

- Local SwiftData storage (schema version 2, migrating from version 1); nothing leaves the Mac. Damaged data is repaired at launch without dropping records; a store that can't be opened is never modified. Failed saves reload from storage; no changes are accepted before data has loaded.

### Project

- Light on memory: about 14 MB after launch and 26 MB after using the popover; closing Settings releases its memory.
- Documentation (requirements, behavior contracts, architecture, data model, design system, security, testing, decisions) and GitHub Actions CI (both test suites, warnings as errors). Pushing a version tag tests, builds Apple silicon and Intel disk images and publishes a GitHub Release.

[Unreleased]: https://github.com/IntendAble/trellis/compare/v0.2.0...HEAD
[0.2.0]: https://github.com/IntendAble/trellis/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/IntendAble/trellis/releases/tag/v0.1.0
