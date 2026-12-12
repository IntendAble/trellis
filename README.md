# Trellis

**A little structure for everything on your mind.**

[![CI](../../actions/workflows/ci.yml/badge.svg?branch=main)](../../actions/workflows/ci.yml?query=branch%3Amain)
[![Release](https://img.shields.io/github/v/release/IntendAble/trellis?include_prereleases)](../../releases/latest)

Trellis is a lightweight, native macOS task manager that lives in the menu bar. Click the icon, a compact popover opens, and your tasks are there — nested up to four levels deep, organized by category and priority, without a main window or a Dock icon getting in the way. Everything stays on your Mac.

> **Status: 0.1.0.** Every feature planned for the first release is built and covered by automated tests. Download it for Apple silicon or Intel (below), or build it yourself.

## Download

Get the latest disk image from [Releases](../../releases/latest):

- **Apple silicon** (M1 and later): `Trellis-x.y.z-apple-silicon.dmg`
- **Intel**: `Trellis-x.y.z-intel.dmg`

Not sure which? Apple menu → About This Mac: "Chip" means Apple silicon, "Processor" means Intel. Open the disk image and drag Trellis to Applications.

These builds aren't notarized by Apple, so the first time you open Trellis macOS says it can't check it. Close that message, open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the message about Trellis. You only need to do this once. Each disk image has a `.sha256` checksum next to it.

## Video tour

https://github.com/user-attachments/assets/ee4b9684-9fe2-42a5-907f-c07a32a1b471

A 32-second tour. No player? [Download the video](docs/media/trellis-launch.mp4).

## Screenshots

| | |
|---|---|
| ![The popover with pinned tasks and a nested list](docs/images/popover-light.png) | ![Tasks nested four levels deep with hierarchy guides](docs/images/nested-light.png) |
| ![Priority marks and category colour dots on tasks](docs/images/priorities-categories-light.png) | ![Search results with the path to each task](docs/images/search-dark.png) |
| ![Due dates in the list, dark appearance](docs/images/due-dates-dark.png) | ![The first-start walkthrough card in the popover](docs/images/walkthrough-light.png) |
| ![The popover in Japanese](docs/images/popover-japanese.png) | ![Settings, General tab](docs/images/settings-general.png) |
| ![Settings, Data tab: back up, import, export as Markdown or CSV](docs/images/settings-data.png) | |

Rendered from the app's own views by the app's render tests (sample data).

## Features

| Feature | Status |
|---|---|
| Menu bar popover, no Dock icon, optional menu bar count | Implemented |
| Tasks with nested subtasks (up to 4 levels), drag and drop, indent and outdent | Implemented |
| Independent completion with progress on parents; completed tasks shown in place or hidden | Implemented |
| Notes on any task | Implemented |
| Categories (name, icon, colour, order) and five priority levels | Implemented |
| Due dates (a day, or a day and time) | Implemented |
| Local reminders (up to 3 per task, sound, Mark done / Snooze actions) | Implemented |
| Pinned tasks section and Hidden tasks area | Implemented |
| Search, filtering (category, priority, completion, due) and sorting | Implemented |
| Undo and redo | Implemented |
| Keyboard control (reference in Settings → Shortcuts) | Implemented |
| Settings: appearance, accent colour, row density, open at login, completed tasks, default sort, category colour, menu bar count, categories, notifications | Implemented |
| Global shortcut to open or close the popover from any app (Settings → General) | Implemented |
| Reduce Motion, Increase Contrast and VoiceOver support | Implemented |
| Backup and restore, Markdown and CSV export (Settings → Data) | Implemented |
| First-start walkthrough (gear menu → Show walkthrough) | Implemented |
| 19 languages: English, German, French, Spanish, Italian, Portuguese (Brazil), Japanese, Korean, Chinese (Simplified, Traditional), Dutch, Russian, Polish, Turkish, Swedish, Ukrainian, Hindi, Sinhala, Tamil — translations other than English need review by native speakers ([help translate](docs/TRANSLATING.md)) | Implemented |

The full scope and what comes later live in [docs/ROADMAP.md](docs/ROADMAP.md).

## Technology

- Swift 6, SwiftUI, AppKit where needed
- SwiftData for local storage
- XCTest
- No third-party runtime dependencies
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) generates the Xcode project (development tool only)

**Requires macOS 14 Sonoma or later.**

## Building from source

Prerequisites: Xcode 16 or later, and XcodeGen (`brew install xcodegen`).

```sh
git clone https://github.com/IntendAble/trellis.git
cd trellis
xcodegen generate
open Trellis.xcodeproj
```

Run the tests:

```sh
swift test --package-path Packages/TrellisCore
xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test
```

More detail: [docs/development/SETUP.md](docs/development/SETUP.md), [BUILDING.md](docs/development/BUILDING.md), [DEBUGGING.md](docs/development/DEBUGGING.md). Versions and releases: [RELEASING.md](docs/development/RELEASING.md).

## Documentation

- [Product requirements](docs/PRODUCT_REQUIREMENTS.md)
- [Behavior contracts](docs/BEHAVIOR_CONTRACTS.md) — the source of truth for how Trellis behaves
- [Architecture](docs/ARCHITECTURE.md) · [Data model](docs/DATA_MODEL.md) · [UI design system](docs/UI_DESIGN_SYSTEM.md)
- [Security](docs/SECURITY.md) · [Testing](docs/TESTING.md) · [Decisions](docs/decisions/)

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md) first. Security issues: see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
