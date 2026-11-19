# Testing

## Strategy

| Layer | Target | What it covers | How it runs |
|---|---|---|---|
| Domain (unit) | `TrellisDomainTests` | Every rule in [BEHAVIOR_CONTRACTS.md](BEHAVIOR_CONTRACTS.md): creation, hierarchy, depth, cycles, ordering, delete/restore, completion, progress, categories, priority, pinning, hiding, queries, search, repair, change sets | `swift test` (fast, no app host) |
| Persistence (integration) | `TrellisPersistenceTests` | Record mapping, in-memory and on-disk stores, transactions, relaunch survival, schema version | `swift test` |
| Store and app | `TrellisTests` (hosted) | `TaskStore` pipeline, seeding, recovery after write failure, undo/redo, bootstrap failure | `xcodebuild test` |
| Lifecycle and UI | manual checklist below | Menu bar behavior, focus, Settings activation, appearance | by hand before each milestone merge |

The domain carries the bulk of the tests. UI tests are not relied on for rules.

## Conventions

- XCTest only.
- Test names: `test_<behavior>_<condition>_<expectation>` (shorter forms allowed when unambiguous). Names are referenced from the behavior contracts, so renaming a test means updating the contract.
- Time is injected (`now:` parameters, a fixed `Date(timeIntervalSince1970: 1_800_000_000)` in tests); no test depends on the clock.
- Persistence tests that touch disk use a unique temporary directory and remove it in `tearDown`.
- Write tests first for domain and store code.

## Commands

```sh
swift test --package-path Packages/TrellisCore
xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test
```

Success means `swift test` reports no failures and `xcodebuild` ends with `** TEST SUCCEEDED **`.

## Manual lifecycle checklist

Results are recorded in [ADR 0005](decisions/0005-menu-bar-lifecycle.md).

Run on the latest macOS available, and on macOS 14 when a machine is available.

| ID | Check | Pass when |
|---|---|---|
| ML-1 | Launch the app | Icon appears in the menu bar; no Dock icon; not listed in Cmd+Tab |
| ML-2 | Click the icon, then click it again; open and click elsewhere | Popover opens; closes on second click and on outside click |
| ML-3 | Open the popover | Keyboard focus is inside the popover (typing reaches it) |
| ML-4 | Press Escape with nothing being edited | Popover closes |
| ML-5 | Press Cmd+, or click the settings button while another app is frontmost | Settings window opens in front of other apps |
| ML-6 | Scroll and select a row, close, reopen | Scroll position and selection are intact |
| ML-7 | Press Cmd+N, Cmd+F, Cmd+Z in the popover | Each shortcut reaches the popover's handler |
| ML-8 | Switch system appearance light ↔ dark with the popover open | Colors update immediately |

## Important scenarios

See the "Tests" entry of each contract in [BEHAVIOR_CONTRACTS.md](BEHAVIOR_CONTRACTS.md) for the full mapping.
