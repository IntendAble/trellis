# CLAUDE.md — Trellis

Guide for Claude Code sessions working in this repository.

## What Trellis is

A lightweight, native macOS task manager that lives entirely in the menu bar ("A little structure for everything on your mind."). One click opens a ~360 pt popover with a hierarchical task list. No main window, no Dock icon, no account, no network. Open source, MIT.

**Product goals:** native feel, instant access, minimal UI, local-first, hierarchical tasks, privacy-conscious, well-tested, well-documented.

## Source of truth

1. `docs/BEHAVIOR_CONTRACTS.md` — how Trellis behaves. **Read it before changing behavior.** Changing a contract requires explaining why in the PR/commit.
2. `docs/superpowers/specs/2026-11-19-trellis-design.md` — approved MVP design.
3. `docs/DATA_MODEL.md`, `docs/ARCHITECTURE.md`, `docs/UI_DESIGN_SYSTEM.md`, `docs/decisions/`.

## Stack

Swift 6 (language mode 6, strict concurrency), SwiftUI, AppKit where needed, SwiftData, XCTest, XcodeGen (dev tool). macOS 14+. **No third-party runtime dependencies.**

## Architecture

- `Packages/TrellisCore/Sources/TrellisDomain` — value types (`TaskItem`, `Category`), `TaskTree` (all hierarchy/completion/progress/visibility/query/repair rules), `CategoryCatalog`, change sets, repository protocols. Imports Foundation only.
- `Packages/TrellisCore/Sources/TrellisPersistence` — SwiftData records (`TrellisSchemaV1`, `TrellisSchemaV2` current), migration plan, `PersistenceStack`, `SwiftDataStore` (`@ModelActor`, implements repositories). No SwiftData relationships; links are UUID fields.
- `Trellis/` app target — `App/` (entry, delegate, `AppBootstrap` composition root, `MenuBar/`), `Presentation/` (`Views`, `Components`, `ViewModels` incl. `TaskStore` and `UndoHistory`, `DesignSystem`), `Resources/`.
- `TaskStore` (`@MainActor @Observable`): edit on copies → publish → diff to change sets → serialized repository writes. On write failure: reload from repository, show error, clear undo history.
- Dependency injection through `AppBootstrap` and the SwiftUI environment. No singletons.

## Directory structure

```
project.yml  Trellis.xcodeproj/  Trellis/  TrellisTests/  Packages/TrellisCore/
docs/ (PRODUCT_REQUIREMENTS, ARCHITECTURE, DATA_MODEL, BEHAVIOR_CONTRACTS, UI_DESIGN_SYSTEM,
       SECURITY, TESTING, ROADMAP, decisions/, development/, superpowers/)
.github/ (workflows/ci.yml, workflows/release.yml, issue + PR templates)
```

## Commands

```sh
xcodegen generate                                   # after editing project.yml; commit Trellis.xcodeproj
swift test --package-path Packages/TrellisCore
xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test
python3 -m unittest discover -s scripts -p 'test_*.py'
scripts/build-release.sh arm64|x86_64              # release disk image in build/release/
```
Success = no failures / `** TEST SUCCEEDED **`. Never mask exit codes.

Releases: SemVer, `MARKETING_VERSION` in `project.yml`, dated CHANGELOG section; `.github/workflows/release.yml`, started by hand on `main` with Publish, tags `vX.Y.Z` and publishes Apple silicon and Intel disk images (ad-hoc signed, not notarized). Steps: `docs/development/RELEASING.md`. Tags and pushes need the maintainer's approval.

## Conventions

- Business logic never in SwiftUI views; never bypass repositories.
- Domain types are `Sendable` structs; inject `now: Date` instead of reading the clock in domain code.
- Typed errors (`TaskTreeError`); no `fatalError` for recoverable conditions.
- Naming: types `UpperCamelCase`, files named after their primary type, extensions as `Type+Topic.swift`; tests `test_<behavior>_<condition>_<expectation>`.
- User-visible strings in `Trellis/Resources/Localizable.xcstrings`, sentence case, plain verbs; errors say what happened and what to do. Add a translator `comment:` where meaning is ambiguous. After changing copy run `scripts/sync-strings.sh`; every string needs all 18 languages in the same change (drafts as `needs_review` via `scripts/catalog_tool.py merge`; see `docs/TRANSLATING.md`). TrellisDomain holds no translations — the app passes localized text in (`AppLanguage`).
- Logger subsystem `app.trellis`; never log titles, notes or category names.
- 4-space indent; zero compiler warnings.
- Use the project skill `frontend-design` (`.agents/skills/frontend-design`) for UI and visual design work; native macOS constraints win over web-oriented advice.
- Conventional Commits; small focused commits; feature branches off `develop` (the default) with pull requests into `develop`; `develop` → `main` by pull request; CI and Release run only when started by hand (no automatic runs); `main` stays releasable; hotfixes from `main`.

## Documentation requirements

Every behavior change updates, in the same change: tests, `BEHAVIOR_CONTRACTS.md`, and any affected doc (data model, architecture, README feature status, CHANGELOG `Unreleased`). Never advertise a feature in README as implemented unless it is.

## Data safety rules

- Never delete user data except through an explicit user action; multi-task deletes need confirmation.
- Repair and migrations never drop records. Schema changes = new `VersionedSchema` + migration stage + migration test + docs.
- A store that fails to open is never deleted or recreated automatically.

## Security constraints

Local-only: no network code, no telemetry. Trellis does not encrypt task content; never claim otherwise. Protected/private tasks are deferred (ADR 0006): no LocalAuthentication, CryptoKit or Keychain code.

## Out of MVP scope (do not build without approval)

Protected tasks, iCloud/CloudKit or any sync, accounts/auth, backend/remote APIs, App Store/notarization, payments, collaboration, AI features, widgets, importing other apps' data. (Due dates and local reminders are in scope since ADR 0007; backup, Markdown/CSV export and backup import since ADR 0008; ad-hoc signed release disk images from tags since ADR 0009.)
