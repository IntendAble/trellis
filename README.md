# Trellis

**A little structure for everything on your mind.**

[![CI](../../actions/workflows/ci.yml/badge.svg)](../../actions/workflows/ci.yml)

Trellis is a lightweight, native macOS task manager that lives in the menu bar. Click the icon, a compact popover opens, and your tasks are there — nested up to four levels deep, organized by category and priority, without a main window or a Dock icon getting in the way. Everything stays on your Mac.

> **Status: Pre-alpha — under active development.** The core task list works; organizing features are still being built. The table shows what already works and what is planned for the first release.

## Screenshots

Coming with the first UI milestone.

## Features

| Feature | Status |
|---|---|
| Menu bar popover, no Dock icon | Implemented |
| Tasks with nested subtasks (up to 4 levels), drag and drop | Implemented |
| Independent completion with parent progress | Implemented |
| Categories (name, icon, color, order) | Implemented (filtering by category arrives with search and filters) |
| Five priority levels | Implemented (sorting by priority arrives with search and filters) |
| Due dates (date, or date and time) with a menu bar due count | Implemented (sorting and filtering by date arrive with search and filters) |
| Local reminders (up to 3 per task, sound, Mark done / Snooze actions) | Implemented |
| Pinned tasks section | Planned |
| Hidden tasks area | Planned |
| Search, filtering and sorting | Planned |
| Undo and redo | Implemented |
| Keyboard shortcuts | Implemented (search shortcut arrives with search) |
| Settings (categories, notifications and menu bar count now; appearance, completed tasks, launch at login, default sort later) | Partly implemented |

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
git clone <repository-url> trellis
cd trellis
xcodegen generate
open Trellis.xcodeproj
```

Run the tests:

```sh
swift test --package-path Packages/TrellisCore
xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test
```

More detail: [docs/development/SETUP.md](docs/development/SETUP.md), [BUILDING.md](docs/development/BUILDING.md), [DEBUGGING.md](docs/development/DEBUGGING.md).

## Documentation

- [Product requirements](docs/PRODUCT_REQUIREMENTS.md)
- [Behavior contracts](docs/BEHAVIOR_CONTRACTS.md) — the source of truth for how Trellis behaves
- [Architecture](docs/ARCHITECTURE.md) · [Data model](docs/DATA_MODEL.md) · [UI design system](docs/UI_DESIGN_SYSTEM.md)
- [Security](docs/SECURITY.md) · [Testing](docs/TESTING.md) · [Decisions](docs/decisions/)

## Contributing

Contributions are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) and the [Code of Conduct](CODE_OF_CONDUCT.md) first. Security issues: see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE)
