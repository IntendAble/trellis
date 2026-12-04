# M6 Due Dates, Reminders and Menu Bar Count Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Optional due date (day or day+time) per task, shown on the row and set from a popover; a menu bar count of tasks due today/overdue; local reminders with global rules from Settings.

**Architecture:** Pure rules in `TrellisDomain` (`DueDate`, `DueStatus`, `MenuBarCount`, `ReminderPlan`); schema V2 in `TrellisPersistence` with a lightweight V1→V2 stage; app target adds the row label + popover, menu bar label, a `ReminderScheduler` that reconciles the whole plan against a `NotificationCenterClient`, and two Settings tabs.

**Tech Stack:** Swift 6, SwiftUI, SwiftData, UserNotifications, XCTest. No third-party code.

**Spec:** `docs/superpowers/specs/2026-12-03-due-dates-reminders-design.md` (approved 2026-12-04)

## Global Constraints

- Swift 6 strict concurrency, macOS 14+, zero warnings, no third-party dependencies, no network code.
- Never log titles, notes or category names; log counts only. Logger subsystem `app.trellis`.
- Domain code takes `now: Date` and `calendar: Calendar`; never reads the clock.
- Schema change = `TrellisSchemaV2` + migration stage + migration test + `DATA_MODEL.md`. Migration never drops records.
- Notifications are local (`UNUserNotificationCenter`) only. Permission is requested the first time the user sets a due date, never at launch.
- macOS keeps at most 64 pending notifications per app. Request ids: `due.<taskID>.<offsetMinutes>`, snooze `snooze.<taskID>`.
- `userInfo` carries no user content (ids and setting keys only).
- User-visible strings in `Localizable.xcstrings`, sentence case.
- Every behavior change updates tests, `BEHAVIOR_CONTRACTS.md`, affected docs, README status, CHANGELOG.

## Step 0 result (spike, done 2026-12-04)

A throwaway hosted test in the ad-hoc-signed app (`Signature=adhoc`, id `app.trellis.Trellis`) read notification settings
(`notDetermined`), registered a category with an action, and added and removed a pending calendar request without error.
Delivery after permission is granted can only be checked by hand (TESTING ML-20). Reminders are therefore built (step 4 not deferred).

## Review Focus

1. Time zone change: a `.day` task stays on the same calendar day and its reminder moves to 09:00 local; a `.moment` keeps its instant. → Task 1 `test_dueStatus_day_independentOfTimeZone`, Task 3 `test_plan_day_usesLocalReminderTime`.
2. Undo/redo of a date, or completing/hiding (incl. via a hidden ancestor) a dated task, must leave no stale pending reminder or snooze. → Task 6 `test_reconcile_inactiveTask_removesDueAndSnooze`, `test_reconcile_afterUndo_matchesPlan`.
3. More than 64 reminders: the soonest are kept, pending snoozes count against the cap. → Task 3 `test_plan_capsAtLimit_soonestFirst`.
4. Notification action for a task that was deleted, or that arrives before the store loads: no crash, queued then applied or ignored. → Task 6 `test_action_beforeLoad_isQueued`, `test_action_deletedTask_isIgnored`.
5. Reminder text is computed relative to the fire date, not the scheduling time ("Due tomorrow" in a 1-day-before reminder scheduled a week ahead). → Task 3 `test_sentence_relativeToFireDate`.

---

### Task 1: Domain — DueDate, setDue, DueStatus, MenuBarCount

**Files:**
- Create: `Packages/TrellisCore/Sources/TrellisDomain/Models/DueDate.swift`, `.../Services/TaskTree+Due.swift`, `.../Services/MenuBarCount.swift`
- Modify: `.../Models/TaskItem.swift` (add `due: DueDate? = nil` init param after `hiddenAt`), `.../Services/TaskTreeError.swift` (`invalidDueDate`)
- Test: `Packages/TrellisCore/Tests/TrellisDomainTests/DueDateTests.swift`

**Interfaces — Produces:**
- `public enum DueDate: Sendable, Hashable { case day(year: Int, month: Int, day: Int); case moment(Date) }`
  - `var dayString: String?` (`"2026-12-05"` for `.day`), `static func day(fromString: String) -> DueDate?` (strict `yyyy-MM-dd`, rejects impossible days)
  - `func status(now: Date, calendar: Calendar) -> DueStatus`
  - `func isValid(calendar: Calendar) -> Bool`
- `public enum DueStatus: Sendable, Equatable { case overdue, today, upcoming }`
- `TaskTree.setDue(_ id: UUID, _ due: DueDate?, now: Date, calendar: Calendar = .current) throws` (throws `.invalidDueDate` for impossible days, `.notFound`)
- `TaskTree.isActive(_ id: UUID) -> Bool` = exists, not completed, not effectively hidden
- `TaskTree.dueStatus(of id: UUID, now:calendar:) -> DueStatus?`
- `public enum MenuBarCountMode: String, CaseIterable, Sendable { case dueToday, open, off }`
- `public enum MenuBarCount { static func value(tree: TaskTree, mode: MenuBarCountMode, now: Date, calendar: Calendar) -> Int? }` (nil only for `.off`)

- [ ] **Step 1: Write failing tests** (`DueDateTests`), calendar = gregorian, TZ `Europe/London` unless noted:
  - `test_dayString_roundTrips` (`"2026-12-05"` ↔ `.day(2026,12,5)`), `test_dayFromString_rejectsImpossibleAndMalformed` (`"2026-02-30"`, `"2026-1-5"`, `"x"` → nil)
  - `test_dueStatus_moment` (past instant → overdue; later today → today; tomorrow → upcoming)
  - `test_dueStatus_day_notOverdueUntilDayEnds` (`.day(today)` at 23:59 → today; yesterday → overdue)
  - `test_dueStatus_day_independentOfTimeZone` (same `.day`, now = same instant, calendar TZ `Pacific/Auckland` vs `America/Los_Angeles` evaluates against each zone's local today)
  - `test_setDue_setsAndClears_updatesTimestamp`, `test_setDue_doesNotTouchSubtasks`, `test_setDue_invalidDay_throws`, `test_completing_keepsDue`
  - `test_isActive_falseForCompletedOrHiddenAncestor`
  - `test_menuBarCount_dueToday_countsTodayAndOverdueActiveOnly` (completed overdue and task under hidden parent excluded), `test_menuBarCount_open_countsActive`, `test_menuBarCount_off_isNil`, `test_menuBarCount_none_isZero`
- [ ] **Step 2:** `swift test --package-path Packages/TrellisCore --filter DueDateTests` → Expected: compile failure (types missing).
- [ ] **Step 3:** Implement. `.day` status compares `calendar.dateComponents([.year,.month,.day], from: now)` lexicographically; `.moment` overdue when `d < now`, today when `calendar.isDate(d, inSameDayAs: now)`.
- [ ] **Step 4:** Same command → PASS; full `swift test --package-path Packages/TrellisCore` → PASS.
- [ ] **Step 5:** Commit `feat(domain): due dates, due status and menu bar count`.

### Task 2: Persistence — schema V2 and migration

**Files:**
- Create: `Packages/TrellisCore/Sources/TrellisPersistence/TrellisSchemaV2.swift`
- Modify: `TrellisSchemaV1.swift` (drop the typealiases and the `TaskItem`-mapping members V1 no longer needs only if they stop compiling; V1 records keep their stored properties unchanged), `TrellisMigrationPlan.swift` (schemas `[V1, V2]`, stage `.lightweight(fromVersion: V1, toVersion: V2)`), `PersistenceStack.swift` (V2 schema), `SwiftDataStore.swift` (log count of repaired due fields), `docs/DATA_MODEL.md`
- Test: `Packages/TrellisCore/Tests/TrellisPersistenceTests/MigrationTests.swift`, `MappingTests.swift`

**Interfaces — Produces:** `TaskRecord`/`CategoryRecord` typealiases point at V2. `TrellisSchemaV2.TaskRecord` = V1 fields + `dueDay: String?` + `dueAt: Date?`. Mapping: `.day` → `dueDay`, `.moment` → `dueAt`; reading: `dueAt` wins if both set; unparsable `dueDay` → nil. `TaskRecord.hasInvalidDue: Bool` (both set, or unparsable day) for logging.

- [ ] **Step 1: Failing tests:**
  - `MappingTests.test_taskRecord_roundTripsDayAndMoment`, `test_taskRecord_bothSet_keepsMoment`, `test_taskRecord_badDay_readsNil`
  - `MigrationTests.test_v1Store_opensAsV2_keepingAllFields`: build an on-disk store with `ModelContainer(for: Schema(versionedSchema: TrellisSchemaV1.self), configurations: [ModelConfiguration(url:)])`, insert 2 `TrellisSchemaV1.TaskRecord` (one child, one completed with category id, notes, priority) and 1 `CategoryRecord`, save, release; open with `PersistenceStack.makeContainer(storeURL:)`; assert every field equal and `due == nil`.
  - Update `PersistenceStackTests.test_makeContainer_inMemory_succeeds` stays 2 entities.
- [ ] **Step 2:** `swift test --package-path Packages/TrellisCore --filter "MappingTests|MigrationTests"` → Expected: compile failure.
- [ ] **Step 3:** Implement V2 by copying V1's two `@Model` classes into `TrellisSchemaV2` (version `2.0.0`) and adding the due fields; V1 must stay byte-for-byte compatible in stored properties.
- [ ] **Step 4:** Full package suite → PASS. Then app suite (it builds against the typealiases) → `** TEST SUCCEEDED **`.
- [ ] **Step 5:** Commit `feat(persistence): schema V2 with due dates`.

### Task 3: Domain — reminder plan and due wording

**Files:**
- Create: `Packages/TrellisCore/Sources/TrellisDomain/Services/ReminderPlan.swift`, `Trellis/Presentation/DesignSystem/DueText.swift`
- Test: `Packages/TrellisCore/Tests/TrellisDomainTests/ReminderPlanTests.swift`, `TrellisTests/DueTextTests.swift`

**Interfaces — Produces:**
- `public enum ReminderOffset: Int, CaseIterable, Sendable { case atDue = 0, minutes5 = 5, minutes15 = 15, minutes30 = 30, hour1 = 60, day1 = 1440, days2 = 2880, week1 = 10080 }`
- `public struct ReminderRules: Sendable, Equatable { var isEnabled = true; var offsets: [ReminderOffset?] = [.atDue, nil, nil]; var dateOnlyHour = 9; var dateOnlyMinute = 0; var effectiveOffsets: [ReminderOffset] }` (deduped, nils dropped, order kept)
- `public struct ReminderRequest: Sendable, Equatable { let id: String; let taskID: UUID; let offset: ReminderOffset; let fireDate: Date }`
- `public enum ReminderPlan { static let limit = 64; static func dueInstant(_ due: DueDate, rules: ReminderRules, calendar: Calendar) -> Date?; static func requests(tree: TaskTree, rules: ReminderRules, now: Date, calendar: Calendar, reservedSlots: Int = 0) -> [ReminderRequest] }`
- App: `enum DueText { static func label(_ due: DueDate, now: Date, calendar: Calendar, locale: Locale) -> String; static func sentence(_ due: DueDate, now: Date, calendar: Calendar, locale: Locale) -> String; static func accessibility(_ due: DueDate, status: DueStatus, calendar: Calendar, locale: Locale) -> String }`

- [ ] **Step 1: Failing tests:**
  - `test_plan_momentWithOffsets` (due 17:00, offsets atDue + 1h → fire 17:00 and 16:00, ids `due.<id>.0`, `due.<id>.60`)
  - `test_plan_day_usesLocalReminderTime` (`.day` + atDue fires 09:00 in the calendar's zone; changing zone moves the instant)
  - `test_plan_dropsPastFireDates`, `test_plan_skipsInactiveAndUndated`, `test_plan_disabled_isEmpty`, `test_rules_effectiveOffsets_dedupes`
  - `test_plan_capsAtLimit_soonestFirst` (70 tasks → 64 soonest; `reservedSlots: 2` → 62), result sorted by fire date
  - DueText (locale `en_GB`, TZ London, now Thu 2026-12-03 10:00): `test_label_relativeWords` (Today / Tomorrow / Yesterday), `test_label_weekdayWithinSixDays` ("Tuesday"), `test_label_farDate` ("12 Dec"; next year "12 Dec 2027"), `test_label_momentAppendsTime` ("Today 17:00"), `test_sentence_relativeToFireDate` (`sentence(.moment(Fri 17:00), now: Thu 17:00)` = "Due tomorrow at 17:00"; `.day(today)` = "Due today")
- [ ] **Step 2:** Run `swift test --package-path Packages/TrellisCore --filter ReminderPlanTests` and `xcodebuild … test -only-testing:TrellisTests/DueTextTests` → compile failures.
- [ ] **Step 3:** Implement. Date pieces via `Date.FormatStyle` with the given locale/calendar/timeZone; relative words from `String(localized:)`.
- [ ] **Step 4:** Both → PASS.
- [ ] **Step 5:** Commit `feat(reminders): reminder plan and due wording`.

### Task 4: Row label, date popover, ⌘D, context menu

**Files:**
- Create: `Trellis/Presentation/Components/DueLabel.swift`, `Trellis/Presentation/Components/DuePopover.swift`, `Trellis/Presentation/ViewModels/TaskListModel+Due.swift`
- Modify: `TaskRowView.swift` (hover state, due slot after Spacer/priority, before notes; accessibility), `TaskListView.swift` (popover binding, context "Due date…"), `TaskListModel+Keyboard.swift` (`.editDue`), `MenuBarContent.swift` (⌘D hidden button), `TaskStore.swift` (`invalidDueDate` message), `Localizable.xcstrings`
- Test: `TrellisTests/TaskListDueTests.swift`, `RowPresentationTests.swift`, `WindowCaptureTests.swift` (`test_capture_dueLabels`)

**Interfaces:**
- Consumes: `TaskTree.setDue`, `DueText`, `DueDate.status`.
- Produces on `TaskListModel`: `private(set) var dueEditorID: UUID?`, `func openDueEditor(_ id: UUID)`, `func closeDueEditor()`, `func setDue(_ id: UUID, _ due: DueDate?)` (no-op if unchanged, else one undo step), `var onFirstDueDate: (() -> Void)?` (called after a date is set; Task 6 wires permission), `struct DueDraft { var date: Date; var hasTime: Bool; static func initial(for due: DueDate?, now: Date, calendar: Calendar) -> DueDraft; func dueDate(calendar: Calendar) -> DueDate }`.
- `TaskRowView` gains `dueText: String?`, `dueStatus: DueStatus?`, `isDueEditorOpen: Bool`, `onEditDue: () -> Void`, `onCloseDueEditor: (DueDate??) -> Void` (outer nil = no change), and attaches `.popover(isPresented:)` with `DuePopover` to the label/button slot.

- [ ] **Step 1: Failing tests:**
  - `test_setDue_recordsOneUndoStep`, `test_setDue_sameValue_noUndo`, `test_editDueKey_opensEditorForSelection`, `test_editDueKey_noSelection_ignored`, `test_editDueKey_whileTyping_ignored`
  - `test_dueDraft_initial_noDate_today_nextWholeHour` (now 10:20 → today, hasTime false, time 11:00), `test_dueDraft_initial_existingMoment`, `test_dueDraft_toDueDate_dayVsMoment`
  - `RowPresentationTests.test_accessibilityValue_includesDueAndOverdue`
- [ ] **Step 2:** `xcodebuild … test -only-testing:TrellisTests/TaskListDueTests -only-testing:TrellisTests/RowPresentationTests` → compile failure.
- [ ] **Step 3:** Implement.
  - Row: trailing order priority, date label (or hover calendar button when no date, row hovered or selected, not editing, not context-only), notes, ring. Label `.caption.monospacedDigit()`; red when overdue and active, tertiary when completed, else secondary.
  - Popover: Today / Tomorrow / Next week (today + 7) buttons, `DatePicker(.graphical)` date, "Add time" toggle + `DatePicker(.hourAndMinute)`, "Remove date". Applies `setDue` once on dismiss; "Remove date" applies nil and closes.
  - Context menu: "Due date…" after Category. ⌘D via `KeyCommand.editDue`.
- [ ] **Step 4:** Tests PASS; full app suite → `** TEST SUCCEEDED **`; add `test_capture_dueLabels` (today, overdue, completed, upcoming) and view the PNG.
- [ ] **Step 5:** Commit `feat(ui): due date label and popover`.

### Task 5: Menu bar count

**Files:**
- Create: `Trellis/App/MenuBar/MenuBarLabel.swift`, `Trellis/Presentation/ViewModels/DayClock.swift`, `Trellis/Presentation/Views/Settings/GeneralSettingsView.swift`
- Modify: `TrellisApp.swift`, `SettingsKeys.swift` (`menuBarCount`), `SettingsView.swift`
- Test: `TrellisTests/MenuBarLabelTests.swift`

**Interfaces — Produces:** `@MainActor @Observable final class DayClock { private(set) var now: Date; init(now: @escaping () -> Date = Date.init, center: NotificationCenter = .default); func refresh() }` — refreshes on `.NSCalendarDayChanged`, `NSSystemTimeZoneDidChange`, `NSSystemClockDidChange`, and `NSWorkspace.didWakeNotification`. `MenuBarLabel.countText(store:mode:now:calendar:) -> String?` (nil when off, 0, or store not ready).

- [ ] **Step 1: Failing tests:** `test_countText_hiddenWhenZero`, `test_countText_dueTodayDefault` (mode read from defaults, missing → `.dueToday`), `test_countText_off`, `test_dayClock_refreshesOnDayChange` (post `.NSCalendarDayChanged` on an injected center → `now` updated).
- [ ] **Step 2:** `xcodebuild … -only-testing:TrellisTests/MenuBarLabelTests` → compile failure.
- [ ] **Step 3:** Implement. Label = icon + `Text(count).monospacedDigit()`; General tab gets a Picker "Menu bar count": Due today and overdue / All open tasks / Off, backed by `@AppStorage(SettingsKeys.menuBarCount, store: store.defaults)`.
- [ ] **Step 4:** PASS; full app suite green.
- [ ] **Step 5:** Commit `feat(menubar): due count in the menu bar`.

### Task 6: Reminders — preferences, scheduler, actions, Settings tab, sounds

**Files:**
- Create: `Trellis/Presentation/ViewModels/NotificationPreferences.swift`, `Trellis/App/Reminders/NotificationCenterClient.swift` (protocol + `SystemNotificationCenter`), `Trellis/App/Reminders/ReminderScheduler.swift`, `Trellis/App/Reminders/ReminderContent.swift`, `Trellis/Presentation/Views/Settings/NotificationSettingsView.swift`, `Trellis/Resources/Sounds/{Chime,Pluck,Bell}.wav`, `scripts/generate-sounds.py`
- Modify: `AppDelegate.swift` (notification delegate set in `applicationWillFinishLaunching`), `TrellisApp.swift`, `SettingsView.swift`, `SettingsKeys.swift`, `TaskListModel+Due.swift` (`reveal(_:)`)
- Test: `TrellisTests/ReminderSchedulerTests.swift`, `TrellisTests/NotificationPreferencesTests.swift`, `TrellisTests/Support/FakeNotificationCenter.swift`

**Interfaces:**
- `enum ReminderSound: String, CaseIterable { case none, standard, chime, pluck, bell }` (file names `Chime.wav` …)
- `struct NotificationPreferences: Equatable { var rules: ReminderRules; var sound: ReminderSound = .standard; var showTitles = true; static func load(_ defaults: UserDefaults) -> Self; func save(_ defaults: UserDefaults) }`
- `struct PendingReminder: Equatable, Sendable { id, taskID: UUID?, fireDate: Date, title, body, sound: String, dueKey: String }`
- `protocol NotificationCenterClient: Sendable { func authorization() async -> AuthorizationState; func requestAuthorization() async -> Bool; func pending() async -> [PendingReminder]; func add(_: PendingReminder) async throws; func removePending(_ ids: [String]); func deliveredIDs() async -> [String]; func removeDelivered(_ ids: [String]) }`, `enum AuthorizationState { notDetermined, allowed, denied }`
- `@MainActor final class ReminderScheduler { init(store: TaskStore, center: any NotificationCenterClient, defaults: UserDefaults, calendar: () -> Calendar, now: @escaping () -> Date); func reconcile() async; func handle(action: ReminderAction, taskID: UUID) async; func start() /* observation + system notifications, debounce 0.5 s */; var onOpenTask: ((UUID) -> Void)? }`, `enum ReminderAction { open, markDone, snooze }`
- Content: title = task title or "A task is due"; body = `DueText.sentence(due, now: fireDate…)` plus "\n" + breadcrumb joined " › " for nested tasks when titles shown; category `TASK_DUE`, actions "Mark done", "Snooze 10 min"; `userInfo` = `taskID`, `sound`, `dueKey` (`dayString` or epoch seconds).

- [ ] **Step 1: Failing tests** (fake center records adds/removes):
  - `test_preferences_defaults` (enabled, `[.atDue, nil, nil]`, 09:00, `.standard`, titles on), `test_preferences_roundTrip`
  - `test_reconcile_addsMissing_removesExtra`, `test_reconcile_unchanged_isNoOp`, `test_reconcile_changedTitleOrTime_replaces`, `test_reconcile_soundChange_replacesAll`
  - `test_reconcile_inactiveTask_removesDueAndSnooze` (complete the task; and separately hide its parent), `test_reconcile_dueChanged_dropsSnooze`, `test_reconcile_afterUndo_matchesPlan`, `test_reconcile_removesDeliveredForInactive`
  - `test_reconcile_hiddenTitles_usesGenericTitle_noBreadcrumb`
  - `test_action_markDone_completesOnce` (already completed stays completed), `test_action_snooze_addsSnoozeTenMinutes`, `test_action_beforeLoad_isQueued`, `test_action_deletedTask_isIgnored`, `test_action_open_callsOnOpenTask`
  - `test_firstDueDate_requestsPermissionOnlyWhenNotDetermined`
- [ ] **Step 2:** `xcodebuild … -only-testing:TrellisTests/ReminderSchedulerTests -only-testing:TrellisTests/NotificationPreferencesTests` → compile failure.
- [ ] **Step 3:** Implement. Real client uses `UNCalendarNotificationTrigger` with full date components; snooze uses a 600 s interval trigger. Reconcile only touches `due.`/`snooze.` ids. Open action: `TaskListModel.reveal(id)` (select, expand ancestors) then click the status item button found through `NSApp.windows` (`NSStatusBarWindow`); if not found, selection only. Settings → Notifications tab: Reminders toggle, three pickers, date-only time picker, sound picker with a play button (`NSSound`), titles toggle, permission line with "Open System Settings" (`x-apple.systempreferences:com.apple.Notifications-Settings.extension`). Sounds: `scripts/generate-sounds.py` (stdlib `wave`, ≤ 1 s, 44.1 kHz mono) writes the three files.
- [ ] **Step 4:** PASS; full app suite green.
- [ ] **Step 5:** Commit `feat(reminders): local reminders with actions and settings`.

### Task 7: Docs

**Files:** `docs/BEHAVIOR_CONTRACTS.md` (new section Due dates: BC-DUE-1 set/remove, BC-DUE-2 status/overdue, BC-DUE-3 menu bar count, BC-REM-1 reconcile, BC-REM-2 actions, BC-REM-3 permission; BC-KEY-1 gains ⌘D), `docs/UI_DESIGN_SYSTEM.md` (label, popover, Settings tabs, menu bar count), `docs/TESTING.md` (ML-17..ML-22 hand checks incl. delivery, actions, sound, popover open from notification), `docs/DATA_MODEL.md` (if not done in Task 2), `docs/ARCHITECTURE.md` (reminders), `docs/ROADMAP.md` (M6 done), `docs/decisions/0007-local-reminders.md` (spike result), `README.md`, `CHANGELOG.md`.

- [ ] **Step 1:** Write docs; check README claims only what shipped.
- [ ] **Step 2:** Both suites green.
- [ ] **Step 3:** Commit `docs: due dates, reminders and menu bar count`.
