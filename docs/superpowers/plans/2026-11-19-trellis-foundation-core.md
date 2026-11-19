# Trellis Foundation & Core (M0–M3) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the documentation set, a building/testing menu bar app shell with CI, the complete tested task domain (`TaskTree`), SwiftData persistence, and the `TaskStore` with undo — everything the UI plans (M4+) build on.

**Architecture:** Plain Swift value types in a local package (`TrellisDomain`) hold every rule; `TrellisPersistence` maps them to SwiftData records behind repository protocols; the app target holds the `@MainActor @Observable TaskStore`, the composition root, and the menu bar shell. The Xcode project is generated from `project.yml` by XcodeGen.

**Tech Stack:** Swift 6 (language mode 6), SwiftUI + AppKit, SwiftData, XCTest, XcodeGen (dev tool), GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-11-19-trellis-design.md` (read it before any task; section numbers below refer to it).

**Follow-up plans (not in scope here):** M4 core UI, M5 categories & priority UI, M6 pinning & hiding UI, M7 search/filter/sort UI, M8 settings, M9 polish, M10 release QA — written after this plan lands and ADR 0005 records the menu bar spike outcome.

## Global Constraints

- Deployment target macOS 14.0; Swift language mode 6 with complete strict concurrency; zero third-party runtime dependencies.
- Bundle ID `app.trellis.Trellis`; logger subsystem `app.trellis`; never log task titles, notes, or category names.
- `LSUIElement = YES`; ad-hoc signing (`CODE_SIGN_IDENTITY = "-"`); builds and tests must not need an Apple team ID.
- Protected/private tasks are out of scope: no LocalAuthentication, CryptoKit, or Keychain code anywhere.
- Max hierarchy depth 4 (root = 1). Priorities `none, low, medium, high, urgent` (raw 0–4), default `none`.
- Default categories seeded on first launch only: Personal, Work, Projects, Learning, Ideas.
- No record is ever deleted except by an explicit user delete; repair and migration never drop records.
- All user-visible strings go through `Trellis/Resources/Localizable.xcstrings`; sentence case; English only.
- License MIT, copyright line `Copyright (c) 2026 The Trellis Authors`.
- Docs never describe a feature as implemented unless it is. README status: "Pre-alpha — under active development".
- Commit messages: Conventional Commits, ending with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Build/test commands (used throughout):
  - `xcodegen generate` (after any `project.yml` change; commit the regenerated `Trellis.xcodeproj`)
  - `swift test --package-path Packages/TrellisCore`
  - `xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test` — success means the output ends with `** TEST SUCCEEDED **`; never pipe through `|| true` or otherwise mask the exit code.

## Review Focus

1. **Pasted multi-line or whitespace-only titles** → newlines collapse to single spaces, surrounding whitespace trimmed, whitespace-only rejected with `.emptyTitle`. Test in Task 8.
2. **Indenting/moving a task that has its own deep subtree** → rejected when `depth(target parent) + subtreeHeight(task) > 4`, even though the task itself would fit. Test in Task 9.
3. **Restoring a deleted subtree after its siblings changed** → restored root goes back to its original index clamped to the current sibling count; siblings renumber contiguously; if the original parent no longer exists it is restored as a root. Test in Task 10.
4. **Persistence failure mid-session** → in-memory state is rebuilt from the repository (the source of truth), the error is surfaced, undo/redo history is cleared; no partial state remains. Test in Task 16.
5. **Unopenable store file at launch** → bootstrap reports failure with the store URL; the file is byte-for-byte untouched. Test in Task 18.

---

## File Structure

```
project.yml                                  XcodeGen spec (Task 5)
Trellis.xcodeproj/                           generated, committed
Trellis/
  Info.plist                                 LSUIElement etc.
  App/TrellisApp.swift                       @main, scenes
  App/AppDelegate.swift                      activation policy, Settings activation helper
  App/AppDependencies.swift                  composition root + AppBootstrap
  App/MenuBar/MenuBarContent.swift           popover root (shell until M4)
  App/MenuBar/StoreErrorView.swift           launch failure state
  Presentation/Views/SettingsView.swift      placeholder tabs (filled in M8)
  Presentation/ViewModels/TaskStore.swift    @Observable store
  Presentation/ViewModels/UndoHistory.swift  snapshot stack
  Presentation/ViewModels/SettingsKeys.swift UserDefaults keys
  Resources/Assets.xcassets                  MenuBarIcon (template), AppIcon, AccentColor
  Resources/Localizable.xcstrings
TrellisTests/
  Support/InMemoryRepository.swift           fake repo with failure injection
  TaskStoreTests.swift  UndoHistoryTests.swift  AppBootstrapTests.swift
Packages/TrellisCore/
  Package.swift
  Sources/TrellisDomain/
    Models/TaskItem.swift  Models/Category.swift  Models/TaskPriority.swift
    Models/CategoryColor.swift  Models/TaskProgress.swift
    Services/TaskTree.swift                  core + creation/editing
    Services/TaskTree+Hierarchy.swift        move/indent/outdent
    Services/TaskTree+Lifecycle.swift        delete/restore/complete/progress
    Services/TaskTree+Attributes.swift       priority/category/pin/hide
    Services/TaskTree+Query.swift            visibleRows/search
    Services/TaskTree+Repair.swift
    Services/TaskQuery.swift                 query value types
    Services/CategoryCatalog.swift           category rules + defaults
    Services/ChangeSets.swift                diffs for persistence
    Services/TitleNormalizer.swift
    Services/TaskTreeError.swift
    Repositories/Repositories.swift          protocols
  Sources/TrellisPersistence/
    TrellisSchemaV1.swift                    @Model records + VersionedSchema
    TrellisMigrationPlan.swift
    PersistenceStack.swift                   container factory, default URL
    SwiftDataStore.swift                     @ModelActor repo
  Tests/TrellisDomainTests/  (one file per TaskTree extension + CategoryCatalogTests, ChangeSetTests, RepairTests)
  Tests/TrellisPersistenceTests/ (MappingTests, SwiftDataStoreTests, PersistenceStackTests)
docs/ ... (Tasks 1–4)
.github/ workflows/ci.yml, ISSUE_TEMPLATE/, PULL_REQUEST_TEMPLATE.md
```

Mapping note for `ARCHITECTURE.md`: the brief's suggested `Domain/`, `Infrastructure/`, `Tests/UnitTests`, `Tests/IntegrationTests` folders map to the package targets above (domain tests = unit, persistence tests = integration).

---

## M0 — Documentation

### Task 1: Open-source repository files

**Files:**
- Create: `.gitignore`, `.editorconfig`, `LICENSE`, `README.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`, `CHANGELOG.md`, `.github/ISSUE_TEMPLATE/bug_report.yml`, `.github/ISSUE_TEMPLATE/feature_request.yml`, `.github/ISSUE_TEMPLATE/config.yml`, `.github/PULL_REQUEST_TEMPLATE.md`

**Interfaces:**
- Produces: README sections that later plans update (Status, Features table with Implemented/Planned column).

- [ ] **Step 1: Write the files**
  - `.gitignore`: Xcode/Swift (`.build/`, `DerivedData/`, `xcuserdata/`, `*.xcuserstate`, `.swiftpm/`, `.DS_Store`). Do **not** ignore `Trellis.xcodeproj`.
  - `.editorconfig`: UTF-8, LF, final newline, 4-space indent for `*.swift`, 2-space for `*.yml`/`*.yaml`/`*.json`, trim trailing whitespace except `*.md`.
  - `LICENSE`: MIT text with the Global Constraints copyright line.
  - `README.md`: name, tagline "A little structure for everything on your mind.", overview, Screenshots section ("Coming with the first UI milestone"), Features table where every feature is marked **Planned**, tech stack, macOS 14+, setup/build/test commands from Global Constraints (link `docs/development/`), Status line, roadmap link, contributing link, license.
  - `CODE_OF_CONDUCT.md`: Contributor Covenant 2.1, contact "via the repository's private security advisory or maintainer email listed in the GitHub profile".
  - `SECURITY.md` (root): supported versions (none released yet), report via GitHub private vulnerability reporting, link to `docs/SECURITY.md`.
  - `CHANGELOG.md`: Keep a Changelog 1.1 format, `## [Unreleased]` with "Added: project documentation and design".
  - `CONTRIBUTING.md`: workflow (branch from `main`, feature branch names from spec §13, Conventional Commits, tests + docs updated with every behavior change, behavior contracts are the source of truth), prerequisites (Xcode 16+, XcodeGen via `brew install xcodegen`), commands.
  - Issue templates (GitHub issue forms): bug (macOS version, Trellis version/commit, steps, expected, actual), feature (problem, proposal, "is this in MVP scope?" checkbox pointing to `docs/ROADMAP.md`); `config.yml` disables blank issues.
  - PR template: summary, linked issue, checklist (tests added/updated, `BEHAVIOR_CONTRACTS.md` updated if behavior changed, docs updated, no new dependencies or justified).

- [ ] **Step 2: Verify**
  Run: `grep -c "Planned" README.md && grep -n "Implemented" README.md`
  Expected: count ≥ 8; no row marked Implemented.

- [ ] **Step 3: Commit** — `docs: add open-source repository files`

### Task 2: Product and technical documents + CLAUDE.md

**Files:**
- Create: `docs/PRODUCT_REQUIREMENTS.md`, `docs/ARCHITECTURE.md`, `docs/DATA_MODEL.md`, `docs/SECURITY.md`, `docs/TESTING.md`, `docs/ROADMAP.md`, `docs/decisions/0001-native-swiftui.md`, `docs/decisions/0002-local-first-storage.md`, `docs/decisions/0003-task-hierarchy.md`, `docs/decisions/0004-repository-pattern.md`, `docs/decisions/0006-protected-tasks-deferred.md`, `docs/development/SETUP.md`, `docs/development/BUILDING.md`, `docs/development/DEBUGGING.md`, `CLAUDE.md`

**Interfaces:**
- Consumes: spec §1–§16.
- Produces: `docs/DATA_MODEL.md` is the schema reference Task 14 implements; `docs/TESTING.md` lists the manual lifecycle checklist Task 6 executes.

- [ ] **Step 1: Write the documents** — content comes from the spec; each document restates, never contradicts:
  - PRD: functional requirements numbered `FR-<area>-<n>` (areas: TASK, HIER, DONE, PROG, CAT, PRI, PIN, HIDE, FIND, KEY, SET, APP); non-functional `NFR-<n>` (popover opens < 100 ms with 1,000 tasks, no network access, data local, accessibility labels, dark mode, macOS 14+). Out-of-scope list from spec §2.
  - ARCHITECTURE: spec §6 incl. the store mutation pipeline as amended by Task 16 (failure → reload from repository), lifecycle with the MenuBarExtra/NSPopover decision marked "pending ADR 0005".
  - DATA_MODEL: spec §7 verbatim plus a field table (name, type, SwiftData storage, default, constraint) for `TaskRecord` and `CategoryRecord`, migration policy ("every schema change = new `VersionedSchema` + migration stage + migration test; lightweight only when no data transform").
  - SECURITY (docs): threat model for a local-only app (data at rest is a plain SwiftData file protected by the macOS account and FileVault; no network; logging policy; no telemetry), statement that protected tasks are deferred (link ADR 0006), reporting process.
  - TESTING: test pyramid from spec §12, commands, naming convention `test_<behavior>_<condition>_<expectation>`, manual checklist **ML-1…ML-8**: ML-1 icon appears, no Dock icon, not in Cmd+Tab; ML-2 click opens popover, click again/outside closes; ML-3 keyboard focus lands in popover on open; ML-4 Escape dismisses; ML-5 Cmd+, opens Settings in front of other apps; ML-6 state (scroll/selection) intact after close+reopen; ML-7 Cmd+N/Cmd+F/Cmd+Z reach the popover; ML-8 light/dark switch updates live.
  - ROADMAP: MVP milestones M0–M10 from spec §14; Future (unordered, not commitments): protected tasks, CloudKit sync, import/export, downloadable signed builds, reminders/notifications, widgets, translations, more customization, additional macOS integrations (Shortcuts, global hotkey).
  - ADRs (Michael Nygard format: Status, Context, Decision, Consequences), dated 2026-11-19, Status Accepted; content from spec §4 and §6–§7. ADR 0006 records the drop of protected tasks and what a future design must address (key lifecycle, recovery).
  - development/: SETUP (Xcode 16+, `brew install xcodegen`, `xcodegen generate`), BUILDING (commands, signing note), DEBUGGING (Console.app filter `subsystem:app.trellis`, store location `~/Library/Application Support/Trellis/Trellis.store`, resetting local data manually by quitting and moving the folder aside — never automatic).
  - CLAUDE.md: everything brief §13 lists for it, plus: "read `docs/BEHAVIOR_CONTRACTS.md` before changing behavior", "use the project `frontend-design` skill for UI work", the build/test commands, Global Constraints of this plan.

- [ ] **Step 2: Verify cross-document consistency**
  Run: `grep -rn -i "protect" docs/*.md CLAUDE.md README.md | grep -v -i "deferred\|out of scope\|roadmap\|0006\|future"`
  Expected: no output (protected tasks never appear as an MVP feature).
  Run: `grep -rn "maxDepth\|four levels\|4 levels" docs | head` and confirm each says 4.

- [ ] **Step 3: Commit** — `docs: add product, architecture, data model, testing, roadmap and ADRs`

### Task 3: Behavior contracts

**Files:**
- Create: `docs/BEHAVIOR_CONTRACTS.md`

**Interfaces:**
- Produces: contract IDs `BC-<AREA>-<n>` and the test names listed under each; Tasks 8–17 implement tests with exactly these names.

- [ ] **Step 1: Write the contracts** — one section per area: Creation, Editing, Hierarchy, Deletion & Undo, Completion, Progress, Completed display, Categories, Priority, Pinning, Hiding, Search, Filtering, Sorting, Persistence & Repair, Launch failure. Each contract has: Preconditions, Expected behavior, Edge cases, Failure behavior, Persistence, Tests (test names from Tasks 8–18 of this plan; UI-only behaviors reference a manual check or "M4+ plan"). Rules come from spec §5, §7.3–§7.4, §8, §9 plus the Review Focus items and the amendment in Task 16. Header states: "This document is the source of truth. Changing a contract requires a PR note explaining why."

- [ ] **Step 2: Verify every test name in this plan appears in the contracts**
  Run: `grep -o "test_[a-zA-Z0-9_]*" docs/superpowers/plans/2026-11-19-trellis-foundation-core.md | sort -u > /tmp/plan.txt; grep -o "test_[a-zA-Z0-9_]*" docs/BEHAVIOR_CONTRACTS.md | sort -u > /tmp/bc.txt; comm -23 /tmp/plan.txt /tmp/bc.txt`
  Expected: no output.

- [ ] **Step 3: Commit** — `docs: draft behavior contracts`

### Task 4: UI design system

**Files:**
- Create: `docs/UI_DESIGN_SYSTEM.md`

- [ ] **Step 1: Invoke the `frontend-design` skill** (project skill at `.agents/skills/frontend-design`). Apply its two-pass process translated to native macOS, as spec §10 directs.

- [ ] **Step 2: Write the document** containing:
  - Token plan: semantic color roles mapped to system colors (`labelColor`, `secondaryLabelColor`, `separatorColor`, accent) plus the 12 `CategoryColor` tokens (gray, red, orange, yellow, green, mint, teal, blue, indigo, purple, pink, brown → SwiftUI system colors) and priority treatment (Low/Medium/High/Urgent); type roles on SF Pro text styles; 4-pt base spacing grid with named steps; row height; indentation step per level; corner radii by hierarchy (not one radius everywhere).
  - Layout: ASCII wireframes of the 360-pt popover (default, empty, hidden area, search results, inline editor, delete confirmation) and Settings tabs.
  - The "one memorable element" choice and the review of the plan against generic defaults (what was revised and why).
  - Component specs for every component in brief §12 except protected-task authentication: anatomy, states (default/hover/selected/editing/completed/context-only/disabled), keyboard behavior, accessibility label.
  - Motion (expand/collapse, completion; respects Reduce Motion), copy rules (sentence case, action names consistent across flows, error and empty-state wording), dark mode rules, menu bar glyph brief.

- [ ] **Step 3: Verify** — `grep -n "Protected\|Touch ID" docs/UI_DESIGN_SYSTEM.md` → no output; every component in brief §12 (minus protected) has a heading.

- [ ] **Step 4: Commit** — `docs: add UI design system`

---

## M1 — Foundation

### Task 5: Project skeleton (XcodeGen + package + test targets)

**Files:**
- Create: `project.yml`, `Trellis/Info.plist`, `Trellis/App/TrellisApp.swift` (minimal), `Trellis/Resources/Assets.xcassets/**`, `Trellis/Resources/Localizable.xcstrings`, `Packages/TrellisCore/Package.swift`, `Packages/TrellisCore/Sources/TrellisDomain/TrellisDomain.swift`, `Packages/TrellisCore/Sources/TrellisPersistence/TrellisPersistence.swift`, `Packages/TrellisCore/Tests/TrellisDomainTests/SmokeTests.swift`, `Packages/TrellisCore/Tests/TrellisPersistenceTests/SmokeTests.swift`, `TrellisTests/SmokeTests.swift`, generated `Trellis.xcodeproj`

**Interfaces:**
- Produces: package products `TrellisDomain`, `TrellisPersistence` (persistence depends on domain); app target `Trellis`; hosted unit test target `TrellisTests` with `@testable import Trellis`.

- [ ] **Step 1: Install XcodeGen** — `brew install xcodegen`; `xcodegen --version` prints a version.
- [ ] **Step 2: Write `Package.swift`** — tools 6.0, `platforms: [.macOS(.v14)]`, targets `TrellisDomain`, `TrellisPersistence` (dep TrellisDomain), test targets for each; `swiftLanguageModes: [.v6]`.
- [ ] **Step 3: Write `project.yml`** — project `Trellis`; `options.deploymentTarget.macOS: "14.0"`, `bundleIdPrefix: app.trellis`; settings `SWIFT_VERSION: 6.0`, `CODE_SIGN_IDENTITY: "-"`, `ENABLE_HARDENED_RUNTIME: NO`, `MARKETING_VERSION: 0.1.0`, `CURRENT_PROJECT_VERSION: 1`; local package `TrellisCore` at `Packages/TrellisCore`; target `Trellis` (application, sources `Trellis`, info plist `Trellis/Info.plist` with `LSUIElement: true`, `CFBundleDisplayName: Trellis`, `LSMinimumSystemVersion: 14.0`), deps both package products; target `TrellisTests` (bundle.unit-test, host `Trellis`); scheme `Trellis` testing `TrellisTests`.
- [ ] **Step 4: Minimal app** — `TrellisApp` with a `MenuBarExtra("Trellis", systemImage: "list.bullet.indent") { Text("Trellis") }`; smoke tests assert `true` in each test target.
- [ ] **Step 5: Generate and run both test commands**
  Run: `xcodegen generate && swift test --package-path Packages/TrellisCore && xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test`
  Expected: `swift test` reports 2 tests passed; xcodebuild ends with `** TEST SUCCEEDED **`. If `swift test` cannot expand SwiftData macros later (Task 14), the documented fallback is `xcodebuild -scheme TrellisCore-Package test` run inside `Packages/TrellisCore`; record whichever works in BUILDING.md and CI.
- [ ] **Step 6: Commit** — `build: add XcodeGen project, TrellisCore package and test targets`

### Task 6: Menu bar lifecycle spike + ADR 0005

**Files:**
- Create: `Trellis/App/AppDelegate.swift`, `Trellis/App/MenuBar/MenuBarContent.swift`, `Trellis/Presentation/Views/SettingsView.swift`, `docs/decisions/0005-menu-bar-lifecycle.md`
- Modify: `Trellis/App/TrellisApp.swift`, `Trellis/Resources/Assets.xcassets` (add `MenuBarIcon` template image — simple lattice glyph, 18×18 pt PDF/SVG, "Render As: Template")

**Interfaces:**
- Produces: `TrellisApp` scenes (`MenuBarExtra` or AppKit status item) hosting `MenuBarContent()`; `AppDelegate.showSettings()` that activates the app and opens Settings; `Settings { SettingsView() }`.

- [ ] **Step 1: Build primary variant** — `MenuBarExtra { MenuBarContent() } label: { Image("MenuBarIcon") }.menuBarExtraStyle(.window)`; `MenuBarContent` is a 360-pt-wide placeholder with a header, a focused `TextField("Search", …)`, a list of 30 static rows, and a gear button using `SettingsLink` (macOS 14) that also calls `NSApp.activate()`; Cmd+N / Cmd+F / Cmd+Z wired to `.keyboardShortcut` buttons that print via `Logger`.
- [ ] **Step 2: Run the manual checklist ML-1…ML-8** (from `docs/TESTING.md`) on this Mac; record pass/fail per item.
- [ ] **Step 3: If any of ML-2, ML-3, ML-4, ML-5, ML-7 fails** — implement the fallback: `AppDelegate` owns `NSStatusItem` + `NSPopover(behavior: .transient)` hosting `MenuBarContent` via `NSHostingController`; `TrellisApp` keeps only the `Settings` scene and `@NSApplicationDelegateAdaptor`; re-run the checklist.
- [ ] **Step 4: Write ADR 0005** — variant chosen, checklist results for both variants tried, macOS version tested, known limitations (note macOS 14 not tested locally if no such machine; CI only builds).
- [ ] **Step 5: Update `docs/ARCHITECTURE.md` lifecycle section and `docs/TESTING.md`** to reference ADR 0005.
- [ ] **Step 6: Run `xcodebuild ... test`** — `** TEST SUCCEEDED **`.
- [ ] **Step 7: Commit** — `feat: add menu bar lifecycle shell (ADR 0005)`

### Task 7: CI workflow

**Files:**
- Create: `.github/workflows/ci.yml`
- Modify: `docs/development/BUILDING.md` (CI section), `README.md` (CI badge placeholder path `actions/workflows/ci.yml`)

- [ ] **Step 1: Write the workflow** — triggers `push` to `main`, `pull_request`; job `test` on `macos-latest`; steps: checkout, `sudo xcode-select -s` newest `/Applications/Xcode_*.app` (sorted by version), `brew install xcodegen`, `xcodegen generate`, `git diff --exit-code Trellis.xcodeproj` (fails if committed project is stale), package tests (command from Task 5 Step 5), `xcodebuild ... test CODE_SIGNING_ALLOWED=NO`.
- [ ] **Step 2: Validate locally** — `ruby -ryaml -e 'YAML.load_file(".github/workflows/ci.yml")'` exits 0. (Remote run happens when the user pushes; do not push.)
- [ ] **Step 3: Commit** — `ci: build and test on GitHub Actions`

---

## M2 — Domain (TDD, all in `Packages/TrellisCore`)

Run domain tests with `swift test --package-path Packages/TrellisCore --filter TrellisDomainTests.<Class>`. Every test injects `now:` dates; use a fixed `let t0 = Date(timeIntervalSince1970: 1_800_000_000)`.

### Task 8: Models, errors, title normalization, tree core, create/edit

**Files:**
- Create: `Sources/TrellisDomain/Models/{TaskItem,Category,TaskPriority,CategoryColor,TaskProgress}.swift`, `Services/{TaskTree,TaskTreeError,TitleNormalizer}.swift`
- Test: `Tests/TrellisDomainTests/TaskTreeCoreTests.swift`, `TitleNormalizerTests.swift`
- Delete: `Sources/TrellisDomain/TrellisDomain.swift`, domain `SmokeTests.swift`

**Interfaces:**
- Produces (all `public`, all models `Sendable, Equatable, Hashable, Identifiable` where applicable):
  - `struct TaskItem` — fields exactly as spec §7.1; `init(id: UUID = UUID(), parentID: UUID? = nil, title: String, notes: String = "", isCompleted: Bool = false, completedAt: Date? = nil, priority: TaskPriority = .none, categoryID: UUID? = nil, sortIndex: Int = 0, pinnedAt: Date? = nil, hiddenAt: Date? = nil, createdAt: Date, updatedAt: Date)`; computed `isPinned`, `isHidden`.
  - `enum TaskPriority: Int, CaseIterable, Comparable { none, low, medium, high, urgent }`
  - `enum CategoryColor: String, CaseIterable` — the 12 tokens from Task 4.
  - `struct Category` — spec §7.1 fields.
  - `struct TaskProgress { completed: Int; total: Int; var fraction: Double }`
  - `enum TaskTreeError: Error, Equatable { notFound(UUID), emptyTitle, maxDepthExceeded, cycle, noPreviousSibling, alreadyRoot, invalidIndex, duplicateCategoryName, categoryNotFound(UUID) }`
  - `enum TitleNormalizer { static func normalize(_ raw: String) -> String? }` — collapses any run of whitespace/newlines to one space, trims; nil if empty.
  - `struct TaskTree: Sendable, Equatable` with `static let maxDepth = 4`, `init(tasks: [TaskItem])` (trusted input), `var allTasks: [TaskItem]`, `func task(_ id: UUID) -> TaskItem?`, `func children(of parentID: UUID?) -> [TaskItem]` (sorted by `sortIndex`), `func depth(of id: UUID) -> Int`, `func subtreeHeight(of id: UUID) -> Int` (leaf = 1), `func ancestors(of id: UUID) -> [TaskItem]` (root first), `func descendants(of id: UUID) -> [TaskItem]` (depth-first, ordered), `func canAddChild(to id: UUID) -> Bool`, `mutating func create(title: String, parentID: UUID?, categoryID: UUID? = nil, id: UUID = UUID(), now: Date) throws -> TaskItem`, `mutating func rename(_ id: UUID, to title: String, now: Date) throws`, `mutating func setNotes(_ id: UUID, _ notes: String, now: Date) throws`.
  - Internals: dictionary by id + children-by-parent index rebuilt on mutation (builder's choice how).

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_normalize_multilineAndPaddedTitle_collapsesWhitespace() {
      XCTAssertEqual(TitleNormalizer.normalize("  Buy\n\n milk \t now "), "Buy milk now")
      XCTAssertNil(TitleNormalizer.normalize(" \n\t "))
  }
  func test_create_root_appendsAtEndOfRoots()          // 2 roots exist → new sortIndex == 2, parentID nil, createdAt == updatedAt == t0, priority .none
  func test_create_child_appendsAsLastChild()          // sortIndex == existing child count
  func test_create_emptyTitle_throwsEmptyTitle()       // "   " → .emptyTitle, tree unchanged
  func test_create_underLevel4_throwsMaxDepthExceeded()// chain of 4 → create under 4th throws; canAddChild == false
  func test_create_unknownParent_throwsNotFound()
  func test_depthAndAncestors_fourLevelChain()         // depth 1…4; ancestors(of: L4).map(\.id) == [L1,L2,L3]
  func test_rename_updatesTitleAndTimestamp()          // updatedAt == t1, createdAt unchanged
  func test_rename_toWhitespace_throwsAndKeepsTitle()
  func test_setNotes_storesNotesAndBumpsUpdatedAt()
  ```
- [ ] **Step 2: Run** — `--filter TrellisDomainTests.TaskTreeCoreTests` → fails (types missing).
- [ ] **Step 3: Implement** the Interfaces above.
- [ ] **Step 4: Run** `TaskTreeCoreTests` and `TitleNormalizerTests` → all pass.
- [ ] **Step 5: Commit** — `feat(domain): add task models and tree creation/editing`

### Task 9: Hierarchy changes

**Files:**
- Create: `Services/TaskTree+Hierarchy.swift`
- Test: `Tests/TrellisDomainTests/TaskTreeHierarchyTests.swift`

**Interfaces:**
- Consumes: Task 8 `TaskTree`.
- Produces: `mutating func move(_ id: UUID, toParent newParentID: UUID?, at index: Int, now: Date) throws`, `mutating func indent(_ id: UUID, now: Date) throws`, `mutating func outdent(_ id: UUID, now: Date) throws`, `func canIndent(_ id: UUID) -> Bool`, `func canOutdent(_ id: UUID) -> Bool`, `func canMove(_ id: UUID, toParent: UUID?) -> Bool`.
  - `move`: `index` is the position in the destination sibling list **after** removal from the source; valid range `0...count`; else `.invalidIndex`. Rejects `.cycle` if destination is the task or one of its descendants; `.maxDepthExceeded` if `(destination == nil ? 0 : depth(destination)) + subtreeHeight(id) > 4`. Renumbers source and destination siblings contiguously. Only the moved task's `updatedAt` changes.
  - `indent` = move to last child of previous sibling (`.noPreviousSibling`); `outdent` = move to index (parent's index + 1) in grandparent list (`.alreadyRoot`).

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_move_betweenParents_preservesIdentityAndFields()  // all fields except parentID/sortIndex/updatedAt equal
  func test_move_renumbersSourceAndDestinationContiguously()  // sortIndex == 0..<n on both sides
  func test_move_reorderWithinSameParent()                    // [A,B,C] move C to 0 → [C,A,B]
  func test_move_intoOwnDescendant_throwsCycle()
  func test_move_ontoSelf_throwsCycle()
  func test_move_subtreeTooDeep_throwsMaxDepthExceeded()       // task with height 3 moved under a depth-2 parent → throws; tree unchanged
  func test_move_invalidIndex_throws()
  func test_indent_becomesLastChildOfPreviousSibling()
  func test_indent_firstSibling_throwsNoPreviousSibling()
  func test_indent_wouldExceedDepth_throwsAndCanIndentFalse()
  func test_outdent_becomesNextSiblingOfParent()               // [P[A,B,C],Q] outdent B → [P[A,C],B,Q]
  func test_outdent_root_throwsAlreadyRoot()
  ```
- [ ] **Step 2: Run** `--filter TrellisDomainTests.TaskTreeHierarchyTests` → fails.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → pass, and full domain suite still passes.
- [ ] **Step 5: Commit** — `feat(domain): add move, indent and outdent with depth and cycle rules`

### Task 10: Delete/restore, completion, progress

**Files:**
- Create: `Services/TaskTree+Lifecycle.swift`
- Test: `Tests/TrellisDomainTests/TaskTreeLifecycleTests.swift`

**Interfaces:**
- Produces:
  - `struct DeletedSubtree: Sendable, Equatable { let rootID: UUID; let originalParentID: UUID?; let originalIndex: Int; let tasks: [TaskItem] }` (`tasks` = root + descendants, unmodified)
  - `mutating func deleteSubtree(_ id: UUID) throws -> DeletedSubtree` — removes root + all descendants, renumbers former siblings.
  - `func descendantCount(of id: UUID) -> Int` (for the confirmation copy)
  - `mutating func restore(_ deleted: DeletedSubtree) throws` — re-inserts with original ids/fields; parent = original if it exists else root; index = `min(originalIndex, siblingCount)`; renumbers siblings. If the subtree no longer fits under the original parent (depth + height > 4), it is restored as a root instead of throwing. The only error: any id in `deleted.tasks` already exists in the tree → throws `.invalidIndex` and leaves the tree unchanged.
  - `mutating func setCompleted(_ id: UUID, _ completed: Bool, now: Date) throws` — sets `completedAt` to `now` or nil; touches no other task.
  - `func progress(of id: UUID) -> TaskProgress?` — spec §8 Progress (all descendants, hidden included, nil if childless).

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_deleteSubtree_removesAllDescendantsAndRenumbersSiblings()
  func test_deleteThenRestore_returnsIdenticalTree()                  // XCTAssertEqual(treeAfterRestore, originalTree)
  func test_restore_afterSiblingsChanged_clampsIndex()                 // original index 3, now 1 sibling → index 1
  func test_restore_whenParentGone_restoresAsRoot()
  func test_descendantCount_countsAllLevels()
  func test_completeParent_doesNotCompleteChildren()
  func test_reopenParent_doesNotReopenChildren()
  func test_setCompleted_setsAndClearsCompletedAt()
  func test_progress_countsAllDescendantLevels()  // P[A✓[A1✓,A2],B] → completed 2, total 4
  func test_progress_childless_isNil()
  func test_progress_ignoresParentsOwnCompletion()
  func test_progress_includesHiddenDescendants()
  func test_progress_recalculatesAfterMove()      // move completed child out → total and completed drop
  ```
- [ ] **Step 2: Run** `--filter TrellisDomainTests.TaskTreeLifecycleTests` → fails.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(domain): add subtree delete/restore, completion and progress`

### Task 11: Priority, categories, pinning, hiding

**Files:**
- Create: `Services/TaskTree+Attributes.swift`, `Services/CategoryCatalog.swift`
- Test: `Tests/TrellisDomainTests/TaskTreeAttributesTests.swift`, `CategoryCatalogTests.swift`

**Interfaces:**
- Produces:
  - On `TaskTree`: `setPriority(_:_:now:)`, `setCategory(_ id: UUID, _ categoryID: UUID?, now: Date) throws`, `mutating func clearCategory(_ categoryID: UUID, now: Date) -> [UUID]` (returns affected task ids, including hidden/completed), `setPinned(_ id: UUID, _ pinned: Bool, now: Date) throws` (pinning an already pinned task keeps the original `pinnedAt`), `setHidden(_ id: UUID, _ hidden: Bool, now: Date) throws` (same rule for `hiddenAt`), `func isEffectivelyHidden(_ id: UUID) -> Bool`, `func pinnedTasks() -> [TaskItem]` (pinned, not effectively hidden, by `pinnedAt` ascending), `func hiddenRoots() -> [TaskItem]` (own `hiddenAt != nil`, by `hiddenAt` descending), `func breadcrumb(for id: UUID) -> [String]` (ancestor titles, root first).
  - `struct CategoryCatalog: Sendable, Equatable` — `init(categories: [Category])`, `var ordered: [Category]`, `mutating func add(name: String, symbolName: String, color: CategoryColor, id: UUID = UUID(), now: Date) throws -> Category` (appends; name via `TitleNormalizer`; case-insensitive duplicate → `.duplicateCategoryName`), `rename(_:to:now:)`, `setSymbol(_:_:now:)`, `setColor(_:_:now:)`, `move(_ id: UUID, to index: Int, now: Date) throws`, `mutating func remove(_ id: UUID) throws -> Category`, `static func defaults(now: Date) -> [Category]` — Personal/`person`/blue, Work/`briefcase`/indigo, Projects/`folder`/orange, Learning/`book`/green, Ideas/`lightbulb`/yellow, sortIndex 0–4.

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_setPriority_changesOnlyThatTask()
  func test_parentAndChild_canHaveDifferentCategories()
  func test_clearCategory_unassignsAllIncludingHiddenAndCompleted()  // returned ids == expected set; categoryID nil
  func test_pin_nestedTask_keepsIdentityAndShowsBreadcrumb()          // pinnedTasks().first?.id == L3.id; breadcrumb == ["Work","Launch"]
  func test_pinTwice_keepsOriginalPinnedAt()
  func test_pinnedTasks_excludesEffectivelyHidden()
  func test_editPinnedTask_updatesSameRecord()                        // rename via id → pinnedTasks shows new title
  func test_hideParent_hidesWholeSubtree()                            // isEffectivelyHidden for all descendants
  func test_unhideParent_keepsIndependentlyHiddenChildHidden()
  func test_hiddenRoots_listsOnlyOwnHidden_newestFirst()
  func test_catalog_addDuplicateNameCaseInsensitive_throws()
  func test_catalog_renameAndReorder_renumbersSortIndex()
  func test_catalog_defaults_matchSpec()                              // names, symbols, colors, order
  ```
- [ ] **Step 2: Run** both filters → fail.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(domain): add priority, categories, pinning and hiding`

### Task 12: Visible rows, filtering, sorting, search

**Files:**
- Create: `Services/TaskQuery.swift`, `Services/TaskTree+Query.swift`
- Test: `Tests/TrellisDomainTests/TaskTreeQueryTests.swift`

**Interfaces:**
- Produces:
  ```swift
  public enum CategoryFilter: Hashable, Sendable { case all, uncategorized, category(UUID) }
  public enum CompletionFilter: String, CaseIterable, Sendable { case any, open, completed }
  public enum CompletedDisplay: String, CaseIterable, Sendable { case showInPlace, hide }
  public enum TaskSort: String, CaseIterable, Sendable { case custom, priority, created, updated, alphabetical }
  public struct TaskQuery: Equatable, Sendable {
      public var category: CategoryFilter = .all
      public var minimumPriority: TaskPriority? = nil
      public var completion: CompletionFilter = .any
      public var completedDisplay: CompletedDisplay = .showInPlace
      public var revealCompleted: Bool = false        // footer "N completed" reveal
      public var sort: TaskSort = .custom
      public var expanded: Set<UUID> = []
      public var alwaysVisible: Set<UUID> = []        // just-created tasks stay until view changes
      public var isFiltering: Bool { category != .all || minimumPriority != nil || completion != .any }
      public var allowsStructuralEdits: Bool { sort == .custom && !isFiltering }   // spec §8 structural actions
  }
  public struct VisibleRow: Identifiable, Equatable, Sendable {
      public let task: TaskItem; public let depth: Int; public let hasChildren: Bool
      public let isExpanded: Bool; public let isContextOnly: Bool; public let progress: TaskProgress?
      public var id: UUID { task.id }
  }
  public struct SearchResult: Identifiable, Equatable, Sendable { public let task: TaskItem; public let breadcrumb: [String]; public var id: UUID { task.id } }
  extension TaskTree {
      public func visibleRows(_ query: TaskQuery) -> [VisibleRow]
      public func hiddenCompletedCount(_ query: TaskQuery) -> Int   // for footer "N completed"
      public func search(_ text: String, categories: [Category], inHiddenArea: Bool = false) -> [SearchResult]
  }
  ```
  Rules (spec §8 Completed display, Filter, Sort, Search):
  - A task **matches** when: not effectively hidden; category filter passes; priority ≥ minimum; completion rule passes. Completion rule: `.open` → not completed; `.completed` → completed; `.any` → if `completedDisplay == .hide && !revealCompleted` then not completed, else any. `alwaysVisible` ids always match.
  - A row is emitted if it matches (`isContextOnly = false`) or has a matching descendant (`isContextOnly = true`). This makes a completed parent with open descendants appear as context in hide mode.
  - Children are emitted only under expanded rows, except when `query.isFiltering` — then branches containing matches are force-expanded (`isExpanded = true`).
  - Sorting is per sibling group: priority descending, created newest first, updated newest first, alphabetical `localizedStandardCompare` ascending; ties by `sortIndex`.
  - Search: trimmed text empty → `[]`; match = case- and diacritic-insensitive substring (`range(of:options: [.caseInsensitive, .diacriticInsensitive])`) on title, notes, or the task's category name; excludes effectively hidden unless `inHiddenArea`, in which case only effectively hidden tasks; results in tree (depth-first) order.

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_visibleRows_collapsedParentHidesChildren()
  func test_visibleRows_expandedParentShowsChildrenWithDepth()
  func test_visibleRows_excludesEffectivelyHidden()
  func test_categoryFilter_showsAncestorsAsContext()       // child in Work under uncategorized parent → parent isContextOnly
  func test_uncategorizedFilter_matchesNilCategory()
  func test_minimumPriority_filtersBelowLevel()
  func test_completionOpen_excludesCompleted()
  func test_completedDisplayHide_hidesCompletedLeaves()
  func test_completedDisplayHide_keepsCompletedParentWithOpenChildAsContext()
  func test_completedDisplayHide_revealShowsCompleted()
  func test_completionCompleted_showsOnlyCompletedWithContext()
  func test_hiddenCompletedCount_countsSuppressedCompleted()
  func test_alwaysVisible_keepsNonMatchingNewTask()
  func test_sortPriority_ordersUrgentToNoneWithinSiblingsOnly()  // hierarchy preserved
  func test_sortAlphabetical_usesLocalizedStandardCompare()      // "Task 2" before "Task 10"
  func test_sortCreated_newestFirst_tiesBySortIndex()
  func test_allowsStructuralEdits_onlyCustomUnfiltered()
  func test_search_matchesTitleNotesAndCategoryName()
  func test_search_isCaseAndDiacriticInsensitive()                // "cafe" finds "Café"
  func test_search_excludesHiddenOutsideHiddenArea()
  func test_search_inHiddenArea_returnsOnlyHidden()
  func test_search_resultsCarryBreadcrumb()
  ```
- [ ] **Step 2: Run** `--filter TrellisDomainTests.TaskTreeQueryTests` → fail.
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(domain): add visible rows, filters, sorting and search`

### Task 13: Load-time repair and change sets

**Files:**
- Create: `Services/TaskTree+Repair.swift`, `Services/ChangeSets.swift`
- Test: `Tests/TrellisDomainTests/RepairTests.swift`, `ChangeSetTests.swift`

**Interfaces:**
- Produces:
  - `public struct RepairReport: Equatable, Sendable { var orphans, cycles, depthViolations, danglingCategories, reindexedGroups, duplicates: Int; var isEmpty: Bool }`
  - `public static func repaired(_ tasks: [TaskItem], validCategoryIDs: Set<UUID>) -> (tree: TaskTree, report: RepairReport)` — spec §7.4 rules exactly; output count == number of unique ids (duplicate ids: keep the record with the latest `updatedAt`, counted in `duplicates`).
  - `public struct TaskChangeSet: Equatable, Sendable { var upserts: [TaskItem]; var deletions: Set<UUID>; var isEmpty: Bool; static func between(_ old: TaskTree, _ new: TaskTree) -> TaskChangeSet }` (upserts = new-or-changed by value equality, sorted by id for determinism)
  - `public struct CategoryChangeSet: Equatable, Sendable { var upserts: [Category]; var deletions: Set<UUID>; var isEmpty: Bool; static func between(_ old: [Category], _ new: [Category]) -> CategoryChangeSet }`

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_repair_validInput_reportIsEmptyAndTreeEqual()
  func test_repair_missingParent_becomesRoot()
  func test_repair_cycle_earliestCreatedBecomesRoot()      // A→B→A; A older → A.parentID nil
  func test_repair_depthOverflow_reparentsToLevel4()        // 6-level chain → max depth 4; all 6 tasks kept
  func test_repair_danglingCategory_cleared()
  func test_repair_sortIndexGaps_renumbered()               // [0,0,5] → by (sortIndex, createdAt) → [0,1,2]
  func test_repair_duplicateIDs_keepsLatestUpdated()
  func test_repair_neverDropsRecords()                      // random corrupt input of 50 tasks → tree.allTasks.count == unique id count
  func test_changeSet_detectsInsertUpdateDelete()
  func test_changeSet_identicalTrees_isEmpty()
  func test_categoryChangeSet_detectsRemoval()
  ```
- [ ] **Step 2: Run** → fail. **Step 3: Implement.** **Step 4: Run full domain suite** → pass.
- [ ] **Step 5: Commit** — `feat(domain): add load-time repair and change sets`

---

## M3 — Persistence and store

### Task 14: SwiftData schema V1 and container factory

**Files:**
- Create: `Sources/TrellisPersistence/{TrellisSchemaV1,TrellisMigrationPlan,PersistenceStack}.swift`, `Sources/TrellisDomain/Repositories/Repositories.swift`
- Test: `Tests/TrellisPersistenceTests/{MappingTests,PersistenceStackTests}.swift`
- Delete: `TrellisPersistence.swift`, persistence `SmokeTests.swift`

**Interfaces:**
- Produces:
  - Domain protocols:
    ```swift
    public protocol TaskRepository: Sendable {
        func fetchTasks() async throws -> [TaskItem]
        func apply(_ changes: TaskChangeSet) async throws               // one transaction
    }
    public protocol CategoryRepository: Sendable {
        func fetchCategories() async throws -> [Category]
        func apply(_ changes: CategoryChangeSet) async throws
        func deleteCategory(_ id: UUID, updatingTasks: [TaskItem]) async throws  // one transaction
    }
    ```
    (Spec §6.2 sketched `upsert`/`delete`; change sets give one save per mutation, which the spec requires. Note the refinement in `DATA_MODEL.md`/`ARCHITECTURE.md`.)
  - `enum TrellisSchemaV1: VersionedSchema` (version 1.0.0) containing `@Model final class TaskRecord` and `@Model final class CategoryRecord` with fields per `docs/DATA_MODEL.md`, `@Attribute(.unique) var id: UUID`, enums as raw values, `init(_ item: TaskItem)`, `func update(from item: TaskItem)`, `var item: TaskItem` (same for categories; unknown raw values map to `.none` / `.gray`).
  - `enum TrellisMigrationPlan: SchemaMigrationPlan` — schemas `[TrellisSchemaV1.self]`, stages `[]`.
  - `public enum PersistenceStack { public static var defaultStoreURL: URL; public static func makeContainer(storeURL: URL?) throws -> ModelContainer }` — `nil` = in-memory; creates the parent directory if missing; never deletes or overwrites an existing file on failure.

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_taskRecord_roundTripsEveryField()
  func test_categoryRecord_roundTripsEveryField()
  func test_unknownRawValues_mapToDefaults()
  func test_makeContainer_inMemory_succeeds()
  func test_makeContainer_onDiskTempURL_createsStore()
  func test_defaultStoreURL_isApplicationSupportTrellis()   // path ends with "Trellis/Trellis.store"
  ```
- [ ] **Step 2: Run** `swift test --package-path Packages/TrellisCore --filter TrellisPersistenceTests` → fail. (If macro expansion fails under `swift test`, switch to the Task 5 fallback command now and update BUILDING.md + CI.)
- [ ] **Step 3: Implement.** **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(persistence): add SwiftData schema V1 and container factory`

### Task 15: SwiftData repository

**Files:**
- Create: `Sources/TrellisPersistence/SwiftDataStore.swift`
- Test: `Tests/TrellisPersistenceTests/SwiftDataStoreTests.swift`

**Interfaces:**
- Consumes: Task 14 protocols, records, `PersistenceStack`.
- Produces: `@ModelActor public actor SwiftDataStore: TaskRepository, CategoryRepository` (init via the macro's `init(modelContainer:)`). Each `apply`/`deleteCategory` performs all inserts/updates/deletes then a single `modelContext.save()`; on error calls `modelContext.rollback()` and rethrows.

- [ ] **Step 1: Write failing tests** (each uses a temp-directory on-disk store unless named otherwise)
  ```swift
  func test_applyThenFetch_returnsSameTasks()
  func test_applyUpdate_changesExistingRecordNotDuplicate()
  func test_applyDeletions_removesRecords()
  func test_hierarchySurvivesRelaunch()                  // write 4-level tree, drop store+container, new container on same URL → TaskTree equal
  func test_deleteSubtree_singleTransaction()            // apply(changeSet of deleteSubtree) → fetch count reduced by subtree size
  func test_deleteCategory_clearsAssignmentsAtomically()
  func test_categories_applyAndFetch_preserveOrder()
  ```
- [ ] **Step 2: Run** → fail. **Step 3: Implement.** **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(persistence): add SwiftData repository`

### Task 16: TaskStore — load, seed, mutate, persist, recover

**Files:**
- Create: `Trellis/Presentation/ViewModels/{TaskStore,SettingsKeys}.swift`, `TrellisTests/Support/InMemoryRepository.swift`
- Test: `TrellisTests/TaskStoreTests.swift`
- Delete: `TrellisTests/SmokeTests.swift`

**Interfaces:**
- Consumes: domain (`TaskTree`, `CategoryCatalog`, change sets, repair), repository protocols.
- Produces:
  ```swift
  enum SettingsKeys { static let didSeedCategories = "didSeedDefaultCategories"; static let completedDisplay = "completedTasksDisplay"; static let defaultSort = "defaultSort" }
  @MainActor @Observable final class TaskStore {
      enum LoadState: Equatable { case loading, ready, failed(String) }
      private(set) var tree: TaskTree
      private(set) var catalog: CategoryCatalog
      private(set) var loadState: LoadState
      var lastError: String?                         // user-facing, localized
      init(tasks: any TaskRepository, categories: any CategoryRepository, defaults: UserDefaults, now: @escaping @Sendable () -> Date = Date.init)
      func load() async
      func mutateTasks(_ edit: (inout TaskTree, Date) throws -> Void) async
      func mutateCategories(_ edit: (inout CategoryCatalog, Date) throws -> Void) async
      func deleteCategory(_ id: UUID) async          // catalog.remove + tree.clearCategory, one repository call
      func persistenceIdle() async                   // test hook: awaits queued writes
  }
  final class InMemoryRepository: TaskRepository, CategoryRepository, @unchecked Sendable  // lock-protected; `var failNextApply: Bool`; `var applyCount: Int`
  ```
  Behavior:
  - `load()`: fetch tasks + categories; `TaskTree.repaired(...)`; if report not empty persist the repair change set; seed `CategoryCatalog.defaults` when categories are empty **and** `didSeedCategories` is false, then set the flag; `loadState = .ready`. Fetch error → `.failed(message)`.
  - Mutations: run `edit` on copies with `now()`; a thrown `TaskTreeError` sets `lastError` and changes nothing; otherwise assign new state immediately and enqueue the change set. Writes are serialized (each write awaits the previous one).
  - **Write failure (amends spec §6.2 "roll back"):** re-fetch from the repositories and rebuild state (repository is the source of truth — correct even when later mutations were already applied in memory), set `lastError`, clear undo/redo (Task 17). Record this amendment in `ARCHITECTURE.md` and `BEHAVIOR_CONTRACTS.md`.

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_load_firstLaunch_seedsDefaultCategoriesOnce()     // second store on same defaults+repo after user deleted all categories → not reseeded
  func test_load_repairsAndPersistsCorruptData()              // repo seeded with orphan → after load repo orphan has parentID nil
  func test_load_fetchFailure_setsFailedState()
  func test_mutate_appliesImmediatelyAndPersists()             // tree updated before persistenceIdle; repo has task after
  func test_mutate_domainError_setsLastErrorAndKeepsState()
  func test_mutate_persistFailure_reloadsFromRepository()      // failNextApply → tree equals repo contents; lastError non-nil
  func test_rapidMutations_persistInOrder()                    // 20 creates without awaiting → repo has 20 with contiguous sortIndex
  func test_deleteCategory_clearsTasksInOneRepositoryCall()
  ```
- [ ] **Step 2: Run** `xcodebuild ... test -only-testing:TrellisTests/TaskStoreTests` → fail.
- [ ] **Step 3: Implement.** **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(store): add TaskStore with persistence pipeline and recovery`

### Task 17: Undo/redo

**Files:**
- Create: `Trellis/Presentation/ViewModels/UndoHistory.swift`
- Modify: `TaskStore.swift`
- Test: `TrellisTests/UndoHistoryTests.swift`, additions to `TaskStoreTests.swift`

**Interfaces:**
- Produces:
  ```swift
  struct StoreSnapshot: Equatable, Sendable { let tree: TaskTree; let catalog: CategoryCatalog }
  struct UndoHistory: Sendable {
      static let limit = 50
      mutating func record(_ snapshot: StoreSnapshot)   // push onto undo, clear redo, drop oldest beyond limit
      mutating func undo(current: StoreSnapshot) -> StoreSnapshot?
      mutating func redo(current: StoreSnapshot) -> StoreSnapshot?
      mutating func clear()
      var canUndo: Bool { get }; var canRedo: Bool { get }
  }
  // TaskStore additions
  var canUndo: Bool { get }; var canRedo: Bool { get }
  func undo() async; func redo() async     // persist TaskChangeSet + CategoryChangeSet between current and target snapshot
  ```
  Every successful `mutateTasks`/`mutateCategories`/`deleteCategory` records the pre-mutation snapshot; failed domain edits record nothing. History lives in the store, so it survives popover close and dies with the process (spec §8 Undo).

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_history_undoRedoRoundTrip()
  func test_history_recordClearsRedo()
  func test_history_dropsOldestBeyondLimit()                 // 51 records → 50 undos available
  func test_store_undoDeleteSubtree_restoresIdsAndPositions() // tree equal to pre-delete; repo equal too
  func test_store_undoRedoRename_persists()
  func test_store_failedDomainEdit_recordsNoHistory()
  func test_store_persistFailure_clearsHistory()
  ```
- [ ] **Step 2: Run** → fail. **Step 3: Implement.** **Step 4: Run** → pass.
- [ ] **Step 5: Commit** — `feat(store): add snapshot undo and redo`

### Task 18: Composition root and launch failure state

**Files:**
- Create: `Trellis/App/AppDependencies.swift`, `Trellis/App/MenuBar/StoreErrorView.swift`
- Modify: `Trellis/App/TrellisApp.swift` (or `AppDelegate.swift` if ADR 0005 chose the fallback), `Trellis/App/MenuBar/MenuBarContent.swift`, `Trellis/Resources/Localizable.xcstrings`, `README.md` (no feature status changes yet), `CHANGELOG.md`
- Test: `TrellisTests/AppBootstrapTests.swift`

**Interfaces:**
- Consumes: `PersistenceStack`, `SwiftDataStore`, `TaskStore`.
- Produces:
  ```swift
  enum AppBootstrap {
      case ready(TaskStore)
      case failed(message: String, storeURL: URL)
      @MainActor static func make(storeURL: URL = PersistenceStack.defaultStoreURL, defaults: UserDefaults = .standard) -> AppBootstrap
  }
  ```
  - `MenuBarContent` receives the bootstrap; `.ready` → calls `store.load()` once (on first appearance) and shows a temporary root-task count line ("3 tasks") until M4 replaces it; `.failed` → `StoreErrorView`: message "Trellis couldn't open your task data.", the file path, buttons "Show in Finder" (`NSWorkspace.shared.activateFileViewerSelecting`) and "Quit Trellis". No reset/delete button.
  - Store is passed through the SwiftUI environment (`.environment(store)`); no singletons.

- [ ] **Step 1: Write failing tests**
  ```swift
  func test_bootstrap_validTempURL_isReady()
  func test_bootstrap_corruptStoreFile_failsAndLeavesFileUntouched()  // write 1 KB random bytes to URL; .failed; file bytes identical afterwards
  ```
- [ ] **Step 2: Run** `-only-testing:TrellisTests/AppBootstrapTests` → fail. **Step 3: Implement.** **Step 4: Run** → pass.
- [ ] **Step 5: Manual check** — run the app: popover shows "0 tasks" on a fresh store; Settings still opens (ML-5); quit and relaunch → still works; ML checklist items 1–4 still pass.
- [ ] **Step 6: Full verification**
  Run: `xcodegen generate && git diff --exit-code Trellis.xcodeproj && swift test --package-path Packages/TrellisCore && xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' test`
  Expected: no project diff; all package tests pass; `** TEST SUCCEEDED **`; zero compiler warnings in the build log (`grep -c "warning:"` → 0).
- [ ] **Step 7: Update `CHANGELOG.md`** (Unreleased: domain, persistence, store, menu bar shell — internal, no user features yet) and confirm `BEHAVIOR_CONTRACTS.md` test names all exist in code: `for t in $(grep -o "test_[a-zA-Z0-9_]*" docs/BEHAVIOR_CONTRACTS.md | sort -u); do grep -rq "func $t" Packages TrellisTests || echo "missing $t"; done` → only names explicitly marked "M4+ plan" or manual.
- [ ] **Step 8: Commit** — `feat(app): wire composition root and launch failure state`
