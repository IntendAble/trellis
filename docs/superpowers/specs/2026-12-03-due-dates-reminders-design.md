# Due dates, reminders and menu bar count — design

Status: Approved 2026-12-04

## Intent

Trellis holds "everything on your mind", but some of those things have a deadline. The user wants to give a task an
optional due date (with or without a time), be reminded before it, and see at a glance from the menu bar how much is
due. All of it stays local: dates live in the SwiftData store, reminders are local macOS notifications.

Success: setting a date takes two clicks or one shortcut; a dated task reminds the user at the times they chose in
Settings, with the sound they chose; the menu bar shows how many tasks are due today or overdue, and nothing when none are.

## Goals

- Optional due date per task: date only, or date and time.
- Date shown on the row only when set; the control to add one appears only on hover or selection.
- Global reminder preferences in Settings: on/off, up to 3 reminders per task with fixed offsets, a sound, the reminder
  time for date-only tasks, whether titles appear in notifications.
- Notification actions: Mark done, Snooze 10 minutes; clicking the notification brings Trellis to that task.
- Menu bar count: tasks due today plus overdue (default), all open tasks, or off.

## Non-goals

- Per-task reminder rules (all tasks share the Settings rules; may come later).
- Sorting/filtering by date inside M6 (added to M8, search/filter/sort, after renumbering — see Milestones).
- Recurring tasks, start dates, calendar view, EventKit / Apple Reminders / Calendar integration.
- Badges on the Dock (Trellis has no Dock icon).
- Categories — already planned as M5 (named colour palette, dot on the row); unchanged by this design.

## Anti-goals

- Any network use or sync. Notifications are local (`UNUserNotificationCenter`) only.
- Asking for notification permission at launch. Permission is requested the first time the user sets a due date.
- Losing data in the schema migration.
- A cluttered row: no date chrome on tasks without a date unless hovered or selected.

## Constraints

- Swift 6, SwiftUI, macOS 14+, no third-party dependencies (project rules).
- Reminders were listed as out of MVP scope; the user approved bringing them in (2026-12-03). Record this in a new ADR
  `0007-local-reminders.md` and move "Reminders and notifications" out of ROADMAP "Future possibilities".
- macOS keeps at most 64 pending local notifications per app.
- `UNNotificationSound(named:)` only plays sound files inside the app bundle (or the app's `Library/Sounds`); macOS
  system sounds cannot be referenced, and copying them into the bundle is not allowed by their licence.
- `MenuBarExtra` has no public API to open its window programmatically.
- Notification text is visible on the lock screen and in Notification Center; Trellis never claims task content is private.

## Approaches

**Reminder rules**

1. **Global rules in Settings (chosen).** One set of offsets and one sound for every dated task. Simple UI, matches the
   user's request ("on settings notification preferences like how many notifications for an event").
2. Per-task rules with global defaults. More flexible, but adds a reminder editor to every task. Deferred.
3. Hand dates to Apple Reminders via EventKit. Rejected: data leaves Trellis (possibly to iCloud), heavy permission,
   against the local-first goal.

**Scheduling**

1. **Reconcile the whole set (chosen).** A pure function computes the desired pending notifications from the tree,
   settings and `now`; the app diffs that against what is pending and adds/removes. Idempotent, survives undo/redo,
   crashes, time-zone and clock changes with one code path.
2. Schedule/cancel incrementally inside each mutation. Fewer system calls, but every mutation (complete, delete, undo,
   hide, move under a hidden parent, settings change) needs its own bookkeeping — easy to get wrong.

**Menu bar count:** due today + overdue (chosen default) versus completed/total. Completed/total grows without bound
(12/340) and carries little meaning; "due" answers "do I need to open this now?".

The user asked for a recommendation ("what's better") and approved this set ("go on").

## Design

### Data model (schema V2)

- `TaskItem.due: DueDate?` with
  ```swift
  public enum DueDate: Sendable, Hashable {
      case day(year: Int, month: Int, day: Int)   // date only, a calendar day independent of time zone
      case moment(Date)                            // date and time, an absolute instant
  }
  ```
- `TaskRecord` gains `dueDay: String?` (`"2026-12-05"`) and `dueAt: Date?`; at most one is non-nil.
  Repair: if both are set, keep `dueAt`; an unparsable `dueDay` becomes nil (logged without content).
- `TrellisSchemaV2` + lightweight migration stage V1→V2 + migration test (V1 store with tasks opens as V2, all fields
  kept, `due == nil`). Update `DATA_MODEL.md`.
- `TaskTree.setDue(_ id: UUID, _ due: DueDate?, now:)` — undoable like every other mutation. Subtasks never inherit
  a parent's date. Completing a task keeps its date.

### Domain rules (TrellisDomain, test-driven)

- `DueStatus` for a task at `now` in a `Calendar`: `.overdue`, `.today`, `.upcoming`, `nil` when no date.
  - `.moment(d)`: overdue when `d < now`; today when same calendar day as `now`.
  - `.day(...)`: overdue when the day is before today; today when it is today (a date-only task is not overdue until
    the day ends).
- "Effectively active" = not completed and not effectively hidden. Only active tasks count and remind.
- `MenuBarCount.value(tree:mode:now:calendar:)`:
  - `.dueToday`: active tasks with status `.today` or `.overdue`.
  - `.open`: active tasks.
  - `.off`: nil.
  - A value of 0 shows no number.
- `ReminderPlan.requests(tree:settings:now:calendar:) -> [ReminderRequest]`:
  - For each active dated task and each configured offset, fire date = due instant − offset. For `.day`, the due
    instant is that day at the "date-only reminder time" setting (default 09:00, local time).
  - Drop fire dates ≤ `now`. Sort by fire date, keep the first 64 minus pending snoozes.
  - Request identifier: `"due.<taskID>.<offsetMinutes>"` so the diff is stable.

### Reminder settings (Settings → Notifications tab)

| Setting | Values | Default |
|---|---|---|
| Reminders | on / off | on |
| Reminder 1–3 | none, at due time, 5 min, 15 min, 30 min, 1 h, 1 day, 2 days, 1 week before | 1: at due time; 2–3: none |
| Date-only tasks remind at | time picker | 09:00 |
| Sound | None, Default (system default alert), Chime, Pluck, Bell | Default |
| Show task titles in notifications | on / off (off shows "A task is due") | on |
| Permission status | "Allowed" or "Not allowed — Open System Settings" button | — |

Stored in `UserDefaults` via the store's injected `defaults`. Duplicated offsets collapse to one.
Chime, Pluck and Bell are short sound files generated for this project (MIT, committed under `Trellis/Resources/Sounds`),
not copies of macOS sounds; the builder may change their names and character.

### Scheduling (app target)

- `ReminderScheduler` (`@MainActor`) wraps a `NotificationCenterClient` protocol (real: `UNUserNotificationCenter`;
  tests: fake). It reconciles when:
  - the store publishes a new tree (debounced ~0.5 s),
  - a reminder setting changes,
  - the app launches, the Mac wakes, the time zone or clock changes (`NSSystemClockDidChange`), or the day changes.
- Reconcile: fetch pending requests with the `due.` prefix, remove those not in the plan, add the missing ones. Snooze
  requests (`snooze.<taskID>`) are kept unless their task is no longer active.
- Permission: requested (`.alert, .sound`) the first time the user sets a due date. If denied, dates still work; the row
  and Settings never nag except for the permission status line in Settings.
- Content: title = task title (or "A task is due"); body = due text ("Due today at 17:00", "Due tomorrow"), plus the
  parent breadcrumb for nested tasks when titles are shown. Category `TASK_DUE` with actions **Mark done** and
  **Snooze 10 min**. `userInfo` carries the task ID only.
- Actions: Mark done → `TaskListModel.toggleCompleted` path (undoable). Snooze → schedule `snooze.<taskID>` at now+10 min
  with the same content. Default click → select the task, expand its ancestors, and open the popover (see risks).
- Delivered notifications for tasks that are completed or deleted are removed from Notification Center on reconcile.
- Never log titles or notes; log counts only.

### Row UI

```
  ⌄ ○ Launch website                    Fri 17:00  📄  ◔
      ○ Write copy                      Tomorrow
      ○ Pick photos                         📅          ← hover/selected only, no date set
  ○ Pay rent                            3 Dec           ← red: overdue
```

- Trailing order (after M5 lands): priority mark and category dot as M5 defines them, then date label, notes icon,
  progress ring. The hover-only calendar button takes the date label's slot. M6 is planned after M5 is built, against
  the real row, so the row is not reworked twice.
- Label text, `.caption` with `monospacedDigit`: Today / Tomorrow / Yesterday, weekday name within the next 6 days,
  otherwise "12 Dec" ("12 Dec 2027" outside the current year); timed dates append the locale's short time.
  Colour: secondary; `systemRed` when overdue and active; tertiary when completed. Accessibility value adds
  "due <full date>" and "overdue".
- No date: a `calendar` button appears while the row is hovered or selected (needs row hover tracking).
- Clicking the label or the button opens a popover:
  - quick buttons Today, Tomorrow, Next week,
  - a graphical date picker,
  - an "Add time" switch with a time picker (default time: the next whole hour for today, else 09:00),
  - "Remove date".
  Changes apply on close (one undo step).
- ⌘D opens the popover for the selected task; context menu gains "Due date…".
- Contract updates: BC entries for setting/removing a date, overdue rule, reminders reconcile, count; UI_DESIGN_SYSTEM
  sections for the label, popover and Settings tab.

### Menu bar label

- `MenuBarExtra` label = icon + count text (`.monospacedDigit`, template-coloured) when the count is non-nil and > 0.
- Settings → General: "Menu bar count: Due today and overdue / All open tasks / Off" (default: Due today and overdue).
- Updates on tree change and at the start of each day.

### Milestones

Order agreed: finish and merge M4 → M5 categories (as planned) → **new M6: Due dates, reminders, menu bar count**;
later milestones shift by one. Within M6:

0. Notification spike (throwaway, ~10 min): the ad-hoc-signed Trellis build posts one local notification with an
   action button. **If it fails,** step 4 is deferred: dates and the menu bar count ship, reminders wait until signing
   changes (decided 2026-12-04); ADR 0007 and README record that.
1. Domain + schema V2 + migration.
2. Row label, date popover, ⌘D, context menu.
3. Menu bar count + setting.
4. Reminder plan, scheduler, Settings tab, actions, sounds — kept separable so it can be cut cleanly.

**M8 additions (search, filter, sort; M7 before renumbering), decided 2026-12-04:** a "Due date" sort (dated tasks first, soonest first;
undated after, in custom order; per sibling group like the other sorts) and a "Due" filter (active tasks due today or
overdue, with ancestors as context, like the other filters). The menu bar icon and count are one button, so a
click on the count can't be told apart from a normal open; instead the popover header shows a small "3 due" chip when
the due count is above 0, and clicking it turns the Due filter on. Contracts `BC-SORT`/`BC-FILTER` gain these entries in M8.

## Risks

- **Opening the popover from a notification click.** There is no public `MenuBarExtra` API. Builder's call: try
  clicking the status item's button (found via `NSApp.windows` → `NSStatusBarWindow`); if that is unreliable, fall
  back to selecting the task so the next popover open shows it, and document the limit.
- **Ad-hoc-signed builds and notifications.** Local notifications should work for an ad-hoc-signed app with a stable
  bundle ID, but must be checked by hand early in step 4 (manual test).
- Notifications can't be tested end-to-end in XCTest; the plan and scheduler diff are unit-tested with a fake center,
  delivery is a manual check in `TESTING.md`.

## Builder's calls (settled during review)

- Reconcile compares fire date and content, not just identifiers, so a changed due time or title is rescheduled.
- Changing or removing a task's date drops its pending snooze; completing or deleting it drops the snooze too.
- A notification action that arrives before the store has loaded is queued and applied after load.
- M6 builds only the Settings parts it needs (Notifications tab, menu bar count picker); the rest stays in the Settings milestone.

## Left to the builder

- Exact view/file names, debounce interval, the sound files' design.
- Visual details of the label and popover within `UI_DESIGN_SYSTEM.md` tokens.
- Whether hover tracking uses `onHover` or `onContinuousHover`.
