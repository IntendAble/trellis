# 0010. Menu bar item: AppKit status item and popover

- Status: Accepted
- Date: 2026-12-21
- Supersedes: [0005](0005-menu-bar-lifecycle.md)

## Context

ADR 0005 chose SwiftUI `MenuBarExtra(.window)` and noted that a feature needing to open the popover from code would require the
documented `NSStatusItem` + `NSPopover` fallback. Two features now need it:

- The global shortcut (BC-KEY-2) must open and close the popover from any app. `MenuBarExtra` has no API for this; posting a click
  to its button did not open it on macOS 27.
- Clicking a reminder (BC-REM-2) opens the popover. That clicked the status item's button through a workaround
  (`StatusItemOpener`) that depended on `MenuBarExtra` internals.

The product owner asked on 2026-12-21 for the AppKit version instead of workarounds, keeping the popover's arrow.

## Decision

`MenuBarController` (`App/MenuBar/`) owns an `NSStatusItem` and a `.transient` `NSPopover` hosting `MenuBarContent` through
`NSHostingController`. `TrellisApp` keeps only the `Settings` scene and creates the controller when the app finishes launching.
`open()`, `close()` and `toggle()` serve the icon, the global shortcut and the reminder action. Views close the popover through
the `closePopover` environment action before showing a panel or alert.

The menu bar is drawn by the system in another process, so a click on the icon first takes focus from Trellis, which closes a
transient popover; the click reaches the button about 50 ms later and would reopen it. The controller notes a close caused by
focus loss while the mouse is down in a menu bar and ignores the icon's action within 0.5 s of it.

## Checklist (TESTING ML-1 to ML-8), 2026-12-21, macOS 27, Apple silicon

Checked with real mouse and key events posted to the running debug build, plus `MenuBarControllerTests`:

| Check | Result |
|---|---|
| ML-1 no Dock icon | Pass (unchanged: `LSUIElement`) |
| ML-2 icon click opens, second click and outside click close | Pass |
| ML-3 keyboard focus in popover | Pass |
| ML-4 Escape closes | Pass |
| ML-5 Settings in front (⌘, and gear menu) | Pass |
| ML-6 state kept after reopen | Not rechecked; the hosted view lives as long as the controller |
| ML-7 shortcuts reach popover | Pass for typing and ⌘, |
| ML-8 live appearance switch | Not rechecked |

## Consequences

- More lifecycle code than `MenuBarExtra`, all in `App/MenuBar/MenuBarController.swift`.
- The popover can be opened and closed from code.
- The menu bar label (icon plus count, BC-DUE-3) is set on the status item's button and re-rendered through observation.
- Re-run ML-1 to ML-8 at each milestone merge; ML-6 and ML-8 need a recheck by hand.
