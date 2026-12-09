# Localization Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Trellis in 18 languages from one String Catalog, with checks that keep it complete, and a "Help translate
Trellis" link in Settings → About to a contributor guide on GitHub.

**Architecture:** One catalog, `Trellis/Resources/Localizable.xcstrings`, in the app target. TrellisDomain stays
Foundation-only: the app passes in localized default category names, Markdown labels and import fallbacks.
`scripts/sync-strings.sh` fills the catalog from the build's `.stringsdata`; `scripts/merge-translations.py` writes
drafted translations into it with state `needs_review`.

**Tech Stack:** Swift 6, SwiftUI, String Catalogs, `xcrun xcstringstool`, Python 3 (scripts only), XCTest.

**Spec:** `docs/superpowers/specs/2026-12-09-localization-design.md`

## Global Constraints

- Branch `feature/localization` off `main`. Never `git add -A`; never commit `TrellisTests/WindowCaptureTests.swift`.
- Languages: `de fr es it pt-BR ja ko zh-Hans zh-Hant nl ru pl tr sv uk hi si ta`; development language `en`.
- Zero warnings (`-Xswiftc -warnings-as-errors`, `SWIFT_TREAT_WARNINGS_AS_ERRORS=YES`); `xcodegen generate` after
  project changes, commit `Trellis.xcodeproj`.
- No network code; the link opens in the browser with `NSWorkspace.shared.open`.
- Guide URL: `https://github.com/IntendAble/trellis/blob/main/docs/TRANSLATING.md`.
- Stays English: logs, backup format and keys, CSV header and values.
- Conventional Commits ending `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. A placeholder dropped or reordered in a translation (`%lld`, `%@`, `%1$@`) crashes or garbles text — Task 4 test.
2. Plural keys missing a CLDR category for ru/uk/pl (one/few/many/other) show the wrong form — Task 4 test.
3. German/Japanese text clipped in the 360 pt popover (filter chips, delete bar, walkthrough card, details bar) —
   Task 6 renders, checked by eye.
4. Existing users' stored category names change after updating — Task 1 test that seeding happens only on first launch
   (existing BC-CAT-1 tests) and no rename path is added.
5. A string in code but missing from the catalog ships in English — Task 3 CI check (`git diff --exit-code`).

---

### Task 1: Domain takes localized text from the app

**Files:** `Packages/TrellisCore/Sources/TrellisDomain/Services/CategoryCatalog.swift`, `.../Exporters.swift`,
`.../Backup.swift`; tests `CategoryCatalogTests`, `ExporterTests`, `BackupTests` (existing files; find by name).

**Interfaces (Produces):**
- `CategoryCatalog.defaults(now: Date, names: DefaultCategoryNames = .english) -> [Category]` with
  `public struct DefaultCategoryNames: Sendable { personal, work, projects, learning, ideas: String; static let english }`.
- `public struct MarkdownLabels: Sendable { heading: String /* "Trellis" */; pinned, hidden: String; due: (String) -> String … }`
  — Ruling allowed on exact shape; must cover heading word, "pinned", "hidden", "due ‹date›"; `static let english`.
  `MarkdownExporter.render(tree:catalog:now:calendar:locale:labels: MarkdownLabels = .english)`; dates via
  `setLocalizedDateFormatFromTemplate("dMMMyyyy")` and `"dMMMyyyyHHmm"` in `locale`.
- `BackupCodec.decode(_ data: Data, fallbacks: BackupFallbacks = .english)` with
  `BackupFallbacks { untitledTask, category: String }`; remove the domain's `String(localized:)` calls.

- [ ] Step 1: tests — `test_defaults_useGivenNames`, `test_markdown_usesGivenLabels_andLocaleDateTemplate` (de_DE: "6. Dez. 2026"
  style, assert it contains "Dez"), `test_decode_usesGivenFallbacks`; existing English tests unchanged.
- [ ] Step 2: run `swift test --package-path Packages/TrellisCore --filter …` — Expected: compile failure.
- [ ] Step 3: implement. Step 4: whole core suite green, no warnings.
- [ ] Step 5: commit `refactor(domain): take localized names and labels from the app`.

### Task 2: App language, wiring, English-pinned tests, string audit

**Files:** create `Trellis/Presentation/ViewModels/AppLanguage.swift`; modify `TaskStore.swift` (seeding),
`DataTransferModel.swift` (export + decode), `project.yml` (scheme `test: language: en, region: US`), every view/model
with a bypassing string; test `TrellisTests/AppLanguageTests.swift`.

**Interfaces (Produces):** `enum AppLanguage { static var locale: Locale /* Bundle.main.preferredLocalizations.first */;
static var defaultCategoryNames: DefaultCategoryNames; static var markdownLabels: MarkdownLabels;
static var backupFallbacks: BackupFallbacks }` — each built from `String(localized:comment:)`.

Audit: grep for `Text(verbatim:`, `"\(` building English sentences, `+ "`, `NSAlert`/`messageText`/`informativeText`,
`.help("`, `accessibilityLabel("` with `String` (not key), `NSMenuItem(title:`, `UNMutableNotificationContent` text,
`Logger` excluded. Route each user-visible one through `String(localized:comment:)` or `LocalizedStringKey`; add a
`comment:` where meaning is ambiguous (Hide verb/state, Due, Pin, "N due", Category colour styles, reminder offsets).

- [ ] Step 1: tests — `test_appLanguage_englishValues` (names "Personal"… "Ideas"; labels "pinned"/"hidden"; fallbacks),
  `test_firstLaunchSeeding_usesAppLanguageNames` (fixture seeds through the same path).
- [ ] Step 2: run — Expected: compile failure. Step 3: implement + audit + `xcodegen generate`.
- [ ] Step 4: full app suite green, no warnings.
- [ ] Step 5: commit `feat(i18n): app language for seeded names and exports; localize remaining strings`.

### Task 3: Sync script, filled catalog, CI check

**Files:** create `scripts/sync-strings.sh`; modify `Trellis/Resources/Localizable.xcstrings`, `.github/workflows/ci.yml`.

Script: find `.stringsdata` under the given DerivedData (default: build into `build/strings` with
`xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' -derivedDataPath build/strings
CODE_SIGNING_ALLOWED=NO build`), run `xcrun xcstringstool sync Trellis/Resources/Localizable.xcstrings --stringsdata …`,
then delete entries with `extractionState: stale` (Python, preserving formatting as Xcode writes it: 2-space JSON,
`" : "` separators, sorted keys). CI: after "App tests", run the script on that run's DerivedData (pass
`-derivedDataPath build/ci` to the test step) and `git diff --exit-code Trellis/Resources/Localizable.xcstrings`.

- [ ] Step 1: run the script — Expected: catalog gains every key (≈ several hundred), each with English only.
- [ ] Step 2: run again — Expected: no diff (idempotent).
- [ ] Step 3: full suites green. Step 4: commit `build(i18n): sync the string catalog from code; CI keeps it in sync`.

### Task 4: Draft translations and completeness tests

**Files:** create `scripts/export-strings.py` (keys + English + comment + plural flag → `build/i18n/source.json`),
`scripts/merge-translations.py` (reads `build/i18n/<lang>.json`, writes into the catalog with `state: needs_review`;
plurals as `variations.plural` with the language's CLDR categories), `TrellisTests/LocalizationCatalogTests.swift`;
modify `Localizable.xcstrings`, `project.yml` (`knownRegions`/`developmentLanguage` if needed so all 18 ship).

Drafting: one subagent per language group (≤ 6 agents, e.g. de+nl+sv, fr+it+es+pt-BR, ru+uk+pl+tr, ja+ko,
zh-Hans+zh-Hant, hi+si+ta), each given `source.json`, the rules from the spec's guide section (placeholders, ⌘/⌥
glyphs, short, sentence case, "Trellis" untranslated, `#` tag examples translate the word), and writing
`build/i18n/<lang>.json` as `{key: string | {plural category: string}}`. Spot-check two languages by reading samples.

- [ ] Step 1: tests — `test_catalog_everyKeyHasAllLanguages` (18 languages, non-empty), `test_catalog_placeholdersMatchEnglish`
  (same multiset of `%@`, `%lld`, `%d`, positional `%n$…`), `test_catalog_pluralsHaveRequiredCategories`
  (ru/uk/pl: one, few, many, other; ja/ko/zh: other; others: one, other), `test_catalog_knownLanguagesShip`
  (`Bundle.main.localizations` contains all 18). Load the catalog from the source file path (`#filePath` relative) —
  Ruling allowed if the compiled bundle is easier.
- [ ] Step 2: run — Expected: FAIL (no translations).
- [ ] Step 3: export, draft, merge. Step 4: tests green; full suite green.
- [ ] Step 5: commit `feat(i18n): draft translations for 18 languages (needs review)`.

### Task 5: About link, guide, issue form, docs

**Files:** `Trellis/Presentation/Views/Settings/AboutSettingsView.swift` (link button "Help translate Trellis" →
guide URL, `static let translationGuideURL`), test in `SettingsTests.swift` (`test_about_translationGuideURL_pointsAtGuide`);
create `docs/TRANSLATING.md`, `.github/ISSUE_TEMPLATE/translation.yml`; update `README.md` (languages row + guide
link), `CONTRIBUTING.md` (translations section; code contributors may leave translations to a maintainer),
`CLAUDE.md` (new strings need translator comments and all 18 languages), `docs/BEHAVIOR_CONTRACTS.md` (BC-I18N-1;
BC-SET-2 link; BC-CAT-1 seeding language; BC-DATA-2 Markdown labels/dates), `docs/PRODUCT_REQUIREMENTS.md`,
`docs/ARCHITECTURE.md` (Localization section), `docs/TESTING.md` (checks + ML-44), `CHANGELOG.md`.
Guide content per the spec's "Contributor guide" section, including the per-language status table (all "needs review").

- [ ] Step 1: failing test for the URL constant. Step 2: implement + docs. Step 3: suites green.
- [ ] Step 4: commit `docs(i18n): translation guide and Help translate link`.

### Task 6: Language renders and layout fixes

**Files:** `TrellisTests/WindowCaptureTests.swift` is the user's uncommitted file — do **not** edit it; create
`TrellisTests/LocalizedRenderTests.swift` (popover with tasks + filter chips, delete bar, walkthrough card, Settings →
General, About) writing `<name>-<lang>.png` to the render directory.

- [ ] Step 1: run `xcodebuild … test -only-testing:TrellisTests/LocalizedRenderTests -testLanguage de` (and `ja`, and
  the pseudo-language via `-testLanguage en-XA` if supported, else doubled strings). Expected: PNGs written.
- [ ] Step 2: inspect each image; fix clipping (lineLimit/minimumScaleFactor/fixedSize or shorter translation) — each fix
  ledgered.
- [ ] Step 3: suites green; commit `test(i18n): German and Japanese renders; layout fixes`.
