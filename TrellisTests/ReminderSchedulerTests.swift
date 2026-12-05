import XCTest
import TrellisDomain
@testable import Trellis

@MainActor
final class ReminderSchedulerTests: XCTestCase {
    private var fixture: StoreFixture!
    private var center: FakeNotificationCenter!
    private var scheduler: ReminderScheduler!
    private var model: TaskListModel!
    private var now: Date { fixture.store.currentDate() }

    override func setUp() async throws {
        fixture = await StoreFixture()
        center = FakeNotificationCenter()
        scheduler = ReminderScheduler(store: fixture.store, center: center, defaults: fixture.defaults,
                                      calendar: { Calendar.current }, now: { Date(timeIntervalSince1970: 1_800_000_000) })
        model = fixture.makeModel()
    }

    private func dated(_ title: String, in seconds: TimeInterval, under parent: UUID? = nil) async -> UUID {
        let id = await fixture.add(title, under: parent)
        model.setDue(id, .moment(now.addingTimeInterval(seconds)))
        return id
    }

    private func dueID(_ task: UUID, _ minutes: Int = 0) -> String { "due.\(task.uuidString).\(minutes)" }

    // MARK: Reconcile

    func test_reconcile_addsMissing_removesExtra() async {
        let a = await dated("A", in: 3_600)
        let stale = "due.\(UUID().uuidString).0"
        center.pendingByID[stale] = PendingReminder(
            id: stale, taskID: nil, fireDate: now, title: "x", body: "", sound: "standard", dueKey: "")
        center.pendingByID["other.thing"] = PendingReminder(id: "other.thing", taskID: nil, fireDate: now, title: "", body: "", sound: "", dueKey: "")
        await scheduler.reconcile()
        XCTAssertEqual(Set(center.pendingByID.keys), [dueID(a), "other.thing"])
        XCTAssertEqual(center.removed, [stale])
        XCTAssertEqual(center.pendingByID[dueID(a)]?.fireDate, now.addingTimeInterval(3_600))
        XCTAssertEqual(center.pendingByID[dueID(a)]?.title, "A")
    }

    func test_reconcile_unchanged_isNoOp() async {
        _ = await dated("A", in: 3_600)
        await scheduler.reconcile()
        center.resetLog()
        await scheduler.reconcile()
        XCTAssertEqual(center.added, [])
        XCTAssertEqual(center.removed, [])
    }

    func test_reconcile_changedTitleOrTime_replaces() async {
        let a = await dated("A", in: 3_600)
        await scheduler.reconcile()
        center.resetLog()
        fixture.store.mutateTasks { tree, t in try tree.rename(a, to: "A2", now: t) }
        await scheduler.reconcile()
        XCTAssertEqual(center.added, [dueID(a)])
        XCTAssertEqual(center.pendingByID[dueID(a)]?.title, "A2")
        center.resetLog()
        model.setDue(a, .moment(now.addingTimeInterval(7_200)))
        await scheduler.reconcile()
        XCTAssertEqual(center.added, [dueID(a)])
        XCTAssertEqual(center.pendingByID[dueID(a)]?.fireDate, now.addingTimeInterval(7_200))
    }

    func test_reconcile_soundChange_replacesAll() async {
        let a = await dated("A", in: 3_600)
        let b = await dated("B", in: 7_200)
        await scheduler.reconcile()
        center.resetLog()
        var prefs = NotificationPreferences.load(fixture.defaults)
        prefs.sound = .chime
        prefs.save(fixture.defaults)
        await scheduler.reconcile()
        XCTAssertEqual(Set(center.added), [dueID(a), dueID(b)])
        XCTAssertEqual(center.pendingByID[dueID(a)]?.sound, "chime")
    }

    func test_reconcile_inactiveTask_removesDueAndSnooze() async {
        let parent = await fixture.add("Parent")
        let child = await dated("Child", in: 3_600, under: parent)
        let done = await dated("Done", in: 3_600)
        await scheduler.reconcile()
        await scheduler.handle(action: .snooze, taskID: child)
        await scheduler.handle(action: .snooze, taskID: done)
        XCTAssertNotNil(center.pendingByID["snooze.\(child.uuidString)"])
        model.toggleCompleted(done)
        fixture.store.mutateTasks { tree, t in try tree.setHidden(parent, true, now: t) }
        await scheduler.reconcile()
        XCTAssertEqual(center.pendingByID.keys.sorted(), [])
    }

    func test_reconcile_dueChanged_dropsSnooze() async {
        let a = await dated("A", in: 3_600)
        await scheduler.reconcile()
        await scheduler.handle(action: .snooze, taskID: a)
        await scheduler.reconcile()
        XCTAssertNotNil(center.pendingByID["snooze.\(a.uuidString)"], "unchanged task keeps its snooze")
        model.setDue(a, .moment(now.addingTimeInterval(9_000)))
        await scheduler.reconcile()
        XCTAssertNil(center.pendingByID["snooze.\(a.uuidString)"])
        XCTAssertNotNil(center.pendingByID[dueID(a)])
    }

    func test_reconcile_afterUndo_matchesPlan() async {
        let a = await dated("A", in: 3_600)
        await scheduler.reconcile()
        model.undo()
        await scheduler.reconcile()
        XCTAssertNil(center.pendingByID[dueID(a)])
        model.redo()
        await scheduler.reconcile()
        XCTAssertNotNil(center.pendingByID[dueID(a)])
    }

    func test_reconcile_removesDeliveredForInactive() async {
        let a = await dated("A", in: 3_600)
        let b = await dated("B", in: 3_600)
        center.delivered = [dueID(a), dueID(b), "snooze.\(a.uuidString)", "unrelated"]
        model.toggleCompleted(a)
        await scheduler.reconcile()
        XCTAssertEqual(Set(center.removedDelivered), [dueID(a), "snooze.\(a.uuidString)"])
    }

    func test_reconcile_hiddenTitles_usesGenericTitle_noBreadcrumb() async {
        let parent = await fixture.add("Secret project")
        let child = await dated("Secret step", in: 3_600, under: parent)
        await scheduler.reconcile()
        XCTAssertTrue(center.pendingByID[dueID(child)]?.body.contains("Secret project") == true)
        var prefs = NotificationPreferences.load(fixture.defaults)
        prefs.showTitles = false
        prefs.save(fixture.defaults)
        await scheduler.reconcile()
        let reminder = center.pendingByID[dueID(child)]
        XCTAssertEqual(reminder?.title, "A task is due")
        XCTAssertFalse(reminder?.body.contains("Secret") ?? true)
    }

    func test_reconcile_disabled_removesAll() async {
        let a = await dated("A", in: 3_600)
        await scheduler.reconcile()
        await scheduler.handle(action: .snooze, taskID: a)
        var prefs = NotificationPreferences.load(fixture.defaults)
        prefs.rules.isEnabled = false
        prefs.save(fixture.defaults)
        await scheduler.reconcile()
        XCTAssertEqual(center.pendingByID.count, 0)
    }

    // MARK: Actions

    func test_action_markDone_completesOnce() async {
        let a = await dated("A", in: 3_600)
        await scheduler.handle(action: .markDone, taskID: a)
        XCTAssertEqual(fixture.store.tree.task(a)?.isCompleted, true)
        await scheduler.handle(action: .markDone, taskID: a)
        XCTAssertEqual(fixture.store.tree.task(a)?.isCompleted, true)
        model.undo()
        XCTAssertEqual(fixture.store.tree.task(a)?.isCompleted, false)
    }

    func test_action_snooze_addsSnoozeTenMinutes() async {
        let a = await dated("A", in: 3_600)
        await scheduler.handle(action: .snooze, taskID: a)
        let snooze = center.pendingByID["snooze.\(a.uuidString)"]
        XCTAssertEqual(snooze?.fireDate, Date(timeIntervalSince1970: 1_800_000_000 + 600))
        XCTAssertEqual(snooze?.title, "A")
        XCTAssertEqual(snooze?.taskID, a)
    }

    func test_action_beforeLoad_isQueued() async throws {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        var tree = TaskTree(tasks: [])
        let id = try tree.create(title: "Queued", parentID: nil, now: t0).id
        let repository = InMemoryRepository(tasks: tree.allTasks)
        let suite = "ReminderSchedulerTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = TaskStore(tasks: repository, categories: repository, defaults: defaults, now: { t0 })
        let scheduler = ReminderScheduler(store: store, center: center, defaults: defaults,
                                          calendar: { Calendar.current }, now: { t0 })
        await scheduler.handle(action: .markDone, taskID: id)
        XCTAssertEqual(store.loadState, .loading)
        await store.load()
        await scheduler.reconcile()
        XCTAssertEqual(store.tree.task(id)?.isCompleted, true)
    }

    func test_action_deletedTask_isIgnored() async {
        var opened: [UUID] = []
        scheduler.onOpenTask = { opened.append($0) }
        let ghost = UUID()
        await scheduler.handle(action: .markDone, taskID: ghost)
        await scheduler.handle(action: .snooze, taskID: ghost)
        await scheduler.handle(action: .open, taskID: ghost)
        XCTAssertEqual(center.pendingByID.count, 0)
        XCTAssertEqual(opened, [])
        XCTAssertFalse(fixture.store.canUndo)
    }

    func test_action_open_callsOnOpenTask() async {
        var opened: [UUID] = []
        scheduler.onOpenTask = { opened.append($0) }
        let a = await dated("A", in: 3_600)
        await scheduler.handle(action: .open, taskID: a)
        XCTAssertEqual(opened, [a])
    }

    func test_reveal_selectsAndExpandsAncestors() async {
        let parent = await fixture.add("Parent")
        let child = await fixture.add("Child", under: parent)
        model.reveal(child)
        XCTAssertEqual(model.selection, child)
        XCTAssertTrue(model.expanded.contains(parent))
    }

    // MARK: Permission

    func test_firstDueDate_requestsPermissionOnlyWhenNotDetermined() async {
        center.state = .denied
        await scheduler.dueDateWasSet()
        XCTAssertEqual(center.authorizationRequests, 0)
        center.state = .notDetermined
        await scheduler.dueDateWasSet()
        XCTAssertEqual(center.authorizationRequests, 1)
        await scheduler.dueDateWasSet()
        XCTAssertEqual(center.authorizationRequests, 1, "now allowed, so no second prompt")
    }
}
