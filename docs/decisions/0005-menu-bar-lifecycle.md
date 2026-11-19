# 0005. Menu bar lifecycle: MenuBarExtra (window style)

- Status: Proposed — pending manual checklist ML-3 to ML-8
- Date: 2026-11-19

## Context

Trellis lives only in the menu bar. Two mechanisms can host the SwiftUI popover:

1. SwiftUI `MenuBarExtra` with `.menuBarExtraStyle(.window)` (macOS 13+). Least code, but no API to open or close it programmatically, and keyboard focus, Escape handling and opening Settings from an accessory app have known rough edges.
2. AppKit `NSStatusItem` + `NSPopover` (`.transient`) hosting the SwiftUI root through `NSHostingController`, owned by `AppDelegate`. More code, full control.

The checklist in [TESTING.md](../TESTING.md) (ML-1 to ML-8) decides between them.

## Spike results (2026-11-19, macOS 27.0.1, Xcode 27.0, Apple silicon)

Variant tried: `MenuBarExtra(.window)` with `LSUIElement = YES`, `NSApp.setActivationPolicy(.accessory)`, `SettingsLink` plus explicit `NSApp.activate(ignoringOtherApps:)`, and Cmd+N / Cmd+F / Cmd+Z probe buttons.

| Check | Result | How verified |
|---|---|---|
| ML-1 no Dock icon, not in Cmd+Tab | **Pass** | `lsappinfo` reports `type="UIElement"` for the running app |
| ML-2 open/close by click and outside click | **Pass** | by hand, 2026-11-19: icon click opens, second click closes, outside click closes |
| ML-3 keyboard focus in popover | Pending | needs a person |
| ML-4 Escape closes | Pending | needs a person |
| ML-5 Settings in front | Pending | needs a person |
| ML-6 state kept after reopen | Pending | needs a person |
| ML-7 shortcuts reach popover | Pending | needs a person; check Console for `subsystem:app.trellis category:MenuBar` debug messages |
| ML-8 live appearance switch | Pending | needs a person |

macOS 14 has not been tested; no such machine was available. CI only builds and runs automated tests.

## Decision

Proceed with `MenuBarExtra(.window)` provisionally. If any of ML-2, ML-3, ML-4, ML-5 or ML-7 fails when checked by hand, switch to the `NSStatusItem` + `NSPopover` fallback; only `TrellisApp`, `AppDelegate` and `App/MenuBar/` change, because the popover content is a plain SwiftUI view either way. Update this record with the results and set Status to Accepted.

## Consequences

- Minimal lifecycle code for now.
- The decision is not final until the manual checklist runs; UI milestones (M4+) must not start before it does.
