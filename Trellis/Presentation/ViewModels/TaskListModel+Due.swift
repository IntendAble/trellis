import Foundation
import TrellisDomain

/// Due dates on tasks (BC-DUE-1).
extension TaskListModel {
    /// What a row shows for a task's due date.
    struct DueDisplay: Equatable {
        let text: String
        let status: DueStatus
        let spoken: String
    }

    func dueDisplay(for task: TaskItem) -> DueDisplay? {
        guard let due = task.due else { return nil }
        let now = clock?.now ?? store.currentDate()
        let status = due.status(now: now, calendar: calendar)
        let locale = Locale.autoupdatingCurrent
        return DueDisplay(
            text: DueText.label(due, now: now, calendar: calendar, locale: locale),
            status: status,
            spoken: DueText.accessibility(due, status: status, calendar: calendar, locale: locale)
        )
    }

    /// The popover's starting state for a task.
    func dueDraft(for id: UUID) -> DueDraft {
        DueDraft.initial(for: store.tree.task(id)?.due, now: store.currentDate(), calendar: calendar)
    }

    /// Sets or clears a task's date as one undo step. Setting the same value records nothing.
    func setDue(_ id: UUID, _ due: DueDate?) {
        guard let task = store.tree.task(id), task.due != due else { return }
        let calendar = self.calendar
        changeKeepingSelection { store.mutateTasks { tree, now in try tree.setDue(id, due, now: now, calendar: calendar) } }
        if due != nil, store.tree.task(id)?.due == due { onDueDateSet?() }
    }

    /// Selects a task and expands its ancestors so its row is visible (a reminder was clicked).
    func reveal(_ id: UUID) {
        guard store.tree.task(id) != nil else { return }
        // A reminder can be clicked while search or the Hidden area is showing; the list must be on screen.
        clearSearch()
        if isShowingHidden { showList() }
        for ancestor in store.tree.ancestors(of: id) {
            setExpanded(ancestor.id, true)
        }
        // Filters may leave it out (search results and pinned rows ignore them): keep it shown for now.
        if !rows.contains(where: { $0.id == id && !$0.isContextOnly }) { keepVisible(id) }
        select(id)
        requestScroll()
    }

    func openDueEditor(_ id: UUID) {
        guard store.tree.task(id) != nil else { return }
        commitOpenEditors()
        select(id)
        dueEditorID = id
    }

    /// Closes the popover. `result` is nil when nothing changed, `.some(nil)` to remove the date.
    func finishDueEditor(_ id: UUID, result: DueDate??) {
        if dueEditorID == id { dueEditorID = nil }
        if let result { setDue(id, result) }
    }
}

/// The date being edited in the due date popover.
struct DueDraft: Equatable {
    /// The day, and the time of day when `hasTime` is on.
    var date: Date
    var hasTime: Bool

    /// An existing date as is; a date-only one at 09:00; no date: today at the next whole hour.
    static func initial(for due: DueDate?, now: Date, calendar: Calendar) -> DueDraft {
        switch due {
        case .moment(let date)?:
            return DueDraft(date: date, hasTime: true)
        case let .day(year, month, day)?:
            let date = calendar.dueDates.date(from: DateComponents(year: year, month: month, day: day, hour: 9)) ?? now
            return DueDraft(date: date, hasTime: false)
        case nil:
            // The next full hour, unless that is already tomorrow (23:xx): then 23:59 today, so the default day is
            // today and a time, if added, isn't already past.
            let hour = calendar.dateInterval(of: .hour, for: now)?.end ?? now
            if calendar.dueDates.isDate(hour, inSameDayAs: now) { return DueDraft(date: hour, hasTime: false) }
            let lastMinute = calendar.dueDates.date(bySettingHour: 23, minute: 59, second: 0, of: now) ?? now
            return DueDraft(date: lastMinute, hasTime: false)
        }
    }

    func dueDate(calendar: Calendar) -> DueDate {
        if hasTime { return .moment(date) }
        let parts = calendar.dueDates.dateComponents([.year, .month, .day], from: date)
        return .day(year: parts.year ?? 1, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// Moves to another day, keeping the time of day.
    mutating func setDay(_ day: Date, calendar: Calendar) {
        let dayParts = calendar.dateComponents([.year, .month, .day], from: day)
        let timeParts = calendar.dateComponents([.hour, .minute], from: date)
        var merged = dayParts
        merged.hour = timeParts.hour
        merged.minute = timeParts.minute
        date = calendar.date(from: merged) ?? day
    }
}
