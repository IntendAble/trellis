# Security model

## Scope

Trellis is a local-only, single-user macOS app. It has no network code, no accounts, no backend, and no telemetry.

## What Trellis stores

- Tasks (titles, notes, metadata) and categories in a SwiftData store at `~/Library/Application Support/Trellis/Trellis.store`.
- Preferences (appearance, accent colour, row density, global shortcut, completed-task display, default sort, filters, expansion state, reminder settings, menu bar count) in the app's `UserDefaults`.
- Backups, Markdown and CSV exports only where you save them, and automatic "Before import …" backups in `~/Library/Application Support/Trellis/Backups/` (kept until you delete them). They are plain files and aren't encrypted; treat them like the tasks themselves.
- Pending reminders, held by macOS's notification system. They contain the task title, due wording and parent titles (unless "Show task titles in notifications" is off) and the task's id; delivered reminders can appear on the lock screen and stay in Notification Center. Turn titles off if that matters to you.

The global shortcut (BC-KEY-2) uses `RegisterEventHotKey`: macOS tells Trellis only when that one combination is pressed. Trellis doesn't monitor other keystrokes and asks for no Accessibility or Input Monitoring permission.

## Protection at rest

The store is **not encrypted by Trellis**. It is protected by:

- macOS file permissions on the user's home folder (other local user accounts cannot read it);
- FileVault full-disk encryption, when the user has it enabled (recommended).

Anyone or anything running as the same macOS user (including other apps without sandbox restrictions, and backups such as Time Machine) can read the store. Do not keep secrets such as passwords in Trellis.

## Protected tasks

Encrypted, authentication-gated "protected tasks" were considered and **deferred** out of the MVP. See [ADR 0006](decisions/0006-protected-tasks-deferred.md) for what a future design must address (key lifecycle, recovery, signing requirements). No part of Trellis today claims to protect task content beyond the operating system's protections above.

## Threat assumptions

| Threat | Mitigation |
|---|---|
| Another local user account | macOS home-folder permissions |
| Lost or stolen Mac | FileVault (user's choice) |
| Network attacker | Not applicable: Trellis makes no network connections |
| Leaks through logs | Logs (`os.Logger`, subsystem `app.trellis`) never include titles, notes or category names; only counts and error types |
| Data loss from bugs | Deletes only by explicit user action (tasks with subtasks and categories in use ask first; everything is undoable); no changes before data has loaded; undo; repair never drops records; versioned schema migrations with tests; corrupt stores are never deleted automatically |

Out of scope: malware running as the user, physical attackers with the user's password, and compromised build toolchains.

## Code signing

Development, CI and release builds are ad-hoc signed and not notarized ([ADR 0009](decisions/0009-binary-releases.md)). Release disk images are built by GitHub Actions from a tagged commit, with no secrets other than GitHub's own token, and carry a SHA-256 checksum. macOS warns on first open (Gatekeeper); people confirm with Open Anyway or build from source.

## Reporting vulnerabilities

Use GitHub private vulnerability reporting as described in the root [SECURITY.md](../SECURITY.md).
