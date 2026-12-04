# 0007. Due dates and local reminders in the MVP

- Status: Accepted
- Date: 2026-12-04

## Context

Reminders and notifications were listed as out of MVP scope. The product owner asked on 2026-12-03 for optional due
dates on tasks, configurable reminders (count, offsets, sound) and a due count in the menu bar, and approved the design
in [docs/superpowers/specs/2026-12-03-due-dates-reminders-design.md](../superpowers/specs/2026-12-03-due-dates-reminders-design.md)
on 2026-12-04.

Trellis is built ad-hoc signed, without an Apple team ID. Local notifications are expected to work for such builds,
but this is unverified.

## Decision

- Due dates (date only, or date and time) become part of the MVP, stored in schema V2.
- Reminders are **local** notifications through `UNUserNotificationCenter`; no network, no EventKit, no Apple
  Reminders or Calendar integration. One set of reminder rules in Settings applies to every task.
- Milestone M6 starts with a throwaway check that the ad-hoc-signed build can post a notification. If it cannot, dates
  and the menu bar count still ship and reminders are deferred until signing changes; this ADR is then amended.

## Consequences

- Notification permission is requested the first time a due date is set, never at launch.
- Task titles appear on the lock screen and in Notification Center unless the user turns titles off in Settings.
  Documentation must not describe notification content as private.
- Bundled reminder sounds are original files under the project licence; macOS system sounds are not copied.
- Notification delivery is a manual test; scheduling logic is unit-tested with a fake notification center.

## Spike result (2026-12-04)

The throwaway check ran as a hosted test inside the ad-hoc-signed app (`Signature=adhoc`, bundle id
`app.trellis.Trellis`): it read the notification settings (`notDetermined`), registered a category with an action and
added and removed a pending calendar-triggered request without error. Reminders therefore shipped in M6. Delivery after
permission is granted is checked by hand (TESTING ML-19 to ML-21).
