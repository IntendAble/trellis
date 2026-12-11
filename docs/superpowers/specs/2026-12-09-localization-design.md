# Localization — design

User request 2026-12-09: "what is the best way to do i18n this app. I need this to work with main languages. and also
in settings there should be a link to a guide how ppl can contribute to translations guide on github."

Decided by the user: Claude drafts the first translations, marked for review, and native speakers correct them
(languages ship at once). Languages: the top 10 + more + Sinhala and Tamil (list below).

## Intent and success

Trellis reads naturally in the Mac's language for most users, and anyone can improve a translation without knowing
Swift. Success: every user-visible string goes through the catalog; the 18 languages ship; a missing or broken
string fails a test; a contributor can follow one GitHub page from "I spotted a bad word" to a merged fix.

Anti-goals: translated text that breaks the 360 pt popover layout; translations that silently go stale when English
copy changes; any network code (the app only opens a GitHub link in the browser); claiming a translation was reviewed
when it wasn't.

## Languages (18 + English source)

German (de), French (fr), Spanish (es), Italian (it), Portuguese – Brazil (pt-BR), Japanese (ja), Korean (ko),
Chinese Simplified (zh-Hans), Chinese Traditional (zh-Hant), Dutch (nl), Russian (ru), Polish (pl), Turkish (tr),
Swedish (sv), Ukrainian (uk), Hindi (hi), Sinhala (si), Tamil (ta).

macOS has no system interface in Sinhala or Tamil, but users can still pick them for Trellis: add the language in
System Settings → General → Language & Region (or choose it for Trellis alone under Applications). The guide and the
README say so.

## Approaches

- **Apple String Catalog in the repo (chosen, Claude's call).** One `Localizable.xcstrings` already exists and the
  project already emits strings. Translators edit it in Xcode's catalog editor or as JSON in a pull request. Plurals
  and "needs review" states are built in. No extra service.
- Hosted platform (Weblate / Crowdin) syncing the same file: friendlier for non-developers, but an outside service,
  account and sync bot. Can be added later on top of the catalog; not now.
- Legacy `.strings` files: no plurals UI, no review state. Rejected.

## Design

### Strings

- Fill the catalog from the code: a script `scripts/sync-strings.sh` builds with `SWIFT_EMIT_LOC_STRINGS=YES` and
  runs `xcrun xcstringstool sync` with the produced `.stringsdata`, so the catalog matches the code without opening
  Xcode. Committed result is the source of truth.
- Audit for strings that bypass localization (`Text(verbatim:)` with copy, string building with `+`, interpolated
  English fragments, `NSAlert` texts, menu bar and notification text, Settings labels, error descriptions, accessibility
  labels, help tags) and route them through `String(localized:)` / `LocalizedStringKey` with a translator `comment:`
  where the meaning isn't obvious ("Hide" the verb vs the state, "Due" etc.).
- Plurals ("%lld tasks will become uncategorized") use catalog plural variations for every language (CLDR rules:
  e.g. Russian/Ukrainian/Polish have one/few/many/other; Japanese/Chinese/Korean only other).
- Stays English (not user interface): log messages, the backup file format and its keys, CSV header and its
  `yes/no`/ISO values (spreadsheets and re-imports read them). Claude's call: Markdown export labels (`pinned`,
  `hidden`, `due`) and its `# Trellis — date` heading follow the app language, since people read that file.
- Default categories (Personal, Work, Projects, Learning, Ideas) are seeded in the app language at first launch. Existing
  users keep their stored names (user data is never rewritten).
- Notification text, the reminder sound names, date/time formatting and relative dates already use the system
  formatters; check each uses the user's locale, never a fixed `en_US`.

### Translations

- Claude drafts all 18 languages. Every drafted entry is stored with state `needs_review`; a native speaker's fix or
  confirmation sets it to `translated`. Shipping languages with `needs_review` entries is allowed (user decision);
  the guide lists which languages still need a reviewer.
- Product names and symbols stay as is: "Trellis", ⌘ key glyphs, "#Work" example tags translate the word after `#`.

### Settings link

- Settings → About gets a link button "Help translate Trellis" that opens
  `https://github.com/IntendAble/trellis/blob/main/docs/TRANSLATING.md` in the default browser (`NSWorkspace.open`; no
  network code). This changes BC-SET-2's "It has no links" — the repo now has an address. **The repository must be
  public before a build with this link is shared**, or the link shows a 404.

### Contributor guide (`docs/TRANSLATING.md`, linked from README and CONTRIBUTING)

- Who it's for: anyone fluent, no Swift needed.
- Three ways: (1) open an issue with the "Translation" template (screenshot + better wording) — easiest; (2) edit
  `Trellis/Resources/Localizable.xcstrings` in Xcode's catalog editor and open a pull request; (3) edit the JSON on
  GitHub in the browser (with an example entry and how to set `"state" : "translated"`).
- How to see a language: System Settings → Language & Region → Applications → Trellis.
- Rules: keep `%@`, `%lld`, `%1$@` placeholders and their count; keep ⌘/⌥ glyphs; sentence case where the language
  has case; short — the popover is 360 pt wide; don't translate "Trellis"; plural forms.
- Status table: language, state (needs review / reviewed), reviewer credit (GitHub handle, if they want it).
- Adding a new language: steps, and a note that maintainers run `scripts/sync-strings.sh`.
- New issue form `.github/ISSUE_TEMPLATE/translation.yml` (YAML form, like the existing templates): language, where in the app, current text, suggested text, optional screenshot.

### Checks

- Test (app target): every key in the catalog has an entry for all 18 languages; no entry is empty; placeholders
  (`%@`, `%lld`, `%1$@`…) in each translation match the English ones in kind and count; plural keys have every
  CLDR category the language needs.
- CI check: running `scripts/sync-strings.sh` leaves `Localizable.xcstrings` unchanged (no string in code missing from
  the catalog, none left stale). If running the full build twice in CI is too slow, the test above plus a
  `xcstringstool extract`-based comparison is acceptable.
- Layout: render snapshots (existing `WindowCaptureTests` / `RenderSnapshotTests` style) of the popover, a task row with
  all marks, Settings → General, and the walkthrough card in German (long words) and Japanese, checked by eye for
  clipping; plus a run with the `NSDoubleLocalizedStrings`-style pseudo-language (`-AppleLanguages (en-XA)` or doubled
  strings) to catch truncation.
- Manual: ML-44 — switch Trellis to German, Japanese and Sinhala; walk the popover, a delete confirmation, a reminder
  notification, Settings tabs, the walkthrough; nothing clipped or in English; the About link opens the guide.

## Docs to update

BEHAVIOR_CONTRACTS (new BC-I18N-1; BC-SET-2 link; BC-CAT-1 seeding in app language), PRODUCT_REQUIREMENTS (FR for
languages), ARCHITECTURE (localization section), TESTING (checks + ML-44), README (languages row, link to guide),
CONTRIBUTING (translation section), CHANGELOG, CLAUDE.md (new strings need translator comments and all languages).

## Decisions from the builder check (Claude's calls unless marked)

- **Strings in TrellisCore stay out of the package.** TrellisDomain remains Foundation-only with no resources. The app
  passes localized text in: `CategoryCatalog` seeding takes the default names from the app; `MarkdownExporter` takes a
  small `MarkdownLabels` value (pinned, hidden, due, heading) from the app; Backup import's fallbacks ("Untitled task",
  "Category") are passed in the same way. One catalog only, in the app target.
- **Backup fallbacks** are localized at import: they're created as new data then (not a rewrite of stored data).
- **"App language"** = the language Trellis's UI resolves to (`Bundle.main.preferredLocalizations.first`), which honours a
  per-app language. Used for default category names and Markdown labels. `#tag` parsing matches category names as
  stored, whatever their language.
- **Markdown dates** use locale templates (`setLocalizedDateFormatFromTemplate("dMMMyyyy")` / with `Hm`) in the app
  language's locale instead of fixed patterns.
- **The test scheme is pinned to English** (XcodeGen scheme `language: en`, `region: US`), so existing assertions stay
  valid on any machine.
- **Language renders** run as separate test invocations: `xcodebuild … test -testLanguage de` and `-testLanguage ja`
  (and the pseudo-language) with `-only-testing` the render test class, which writes `<name>-<lang>.png`. Production
  code doesn't change for this.
- **Catalog sync** runs in CI after the normal test build on that build's `.stringsdata` (no second build):
  `scripts/sync-strings.sh` then `git diff --exit-code` on the catalog. Removed strings are deleted from the catalog by
  the script (not left `stale`). The key is the English text, so changing English copy makes a new key with no
  translations, which fails the completeness test until it is translated — copy can't go silently stale.
- **New strings need all 18 languages in the same change**, drafted with state `needs_review` if no reviewer is at
  hand. CONTRIBUTING says code contributors may leave this to a maintainer, who drafts them before merging.

## Left to the builder

Exact translator comments; grouping of the audit into commits; how the placeholder check parses formats; which views
get German/Japanese renders beyond those listed.

## Out of scope

Right-to-left languages (none chosen; Arabic/Hebrew would need a layout pass); a language picker inside Trellis
(macOS already offers one per app); a hosted translation platform; translating user data.
