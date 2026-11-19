# 0001. Native SwiftUI menu bar app

- Status: Accepted
- Date: 2026-11-19

## Context

Trellis must feel like part of macOS, open instantly from the menu bar, and stay light. Cross-platform toolkits (Electron, Tauri, Flutter) add runtime weight and rarely match native menu bar, focus and appearance behavior.

## Decision

Build Trellis in Swift 6 with SwiftUI, using AppKit only where SwiftUI lacks an API (activation policy, status item fallback, Finder reveal). Target macOS 14 Sonoma, the first release with `SettingsLink` and mature `MenuBarExtra` and SwiftData support.

## Consequences

- Native look, accessibility, dark mode and keyboard behavior come largely for free.
- macOS-only; no Windows or Linux version.
- Some menu bar behaviors need verification and possibly AppKit fallbacks (see ADR 0005).
