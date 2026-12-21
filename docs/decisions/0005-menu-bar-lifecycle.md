# 0005. Menu bar lifecycle: MenuBarExtra (window style)

- Status: Superseded by [0010](0010-appkit-status-item.md) on 2026-12-21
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
| ML-3 keyboard focus in popover | **Pass** | by hand, 2026-11-19: typing reaches the popover's search field |
| ML-4 Escape closes | **Pass** | by hand, 2026-11-19: Escape closes the popover |
| ML-5 Settings in front | **Pass** | by hand, 2026-11-19: Settings opens in front of the frontmost app |
| ML-6 state kept after reopen | **Pass** | by hand, 2026-11-19: search text kept after close and reopen (placeholder has no list yet; recheck selection/scroll in M4) |
| ML-7 shortcuts reach popover | **Pass** | by hand, 2026-11-19: log shows Shortcut: new task / find / undo; ⌘F focuses search |
| ML-8 live appearance switch | **Pass** | by hand, 2026-11-19: colors update immediately on Light/Dark switch |

macOS 14 has not been tested; no such machine was available. CI only builds and runs automated tests.

## Decision

Use `MenuBarExtra(.window)`. All checklist items passed on 2026-11-19. The `NSStatusItem` + `NSPopover` fallback stays documented: if a later macOS release or M4 feature breaks one of the checks, only `TrellisApp`, `AppDelegate` and `App/MenuBar/` change, because the popover content is a plain SwiftUI view either way.

## Consequences

- Minimal lifecycle code.
- No programmatic open/close API; features needing it (for example a global hotkey) would require the fallback.
- Re-run ML-1 to ML-8 at each milestone merge; ML-6 must be rechecked with real selection and scrolling in M4.
- macOS 14 remains untested by hand.
