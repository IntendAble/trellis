# Quick Category Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Three faster ways to set a task's category — click the row's dot, ⌥1…⌥9/⌥0, and `#Name` in a title with
suggestions — alongside the existing context menu and details bar.

**Architecture:** Tag parsing is a pure domain enum (`CategoryTag`) in TrellisDomain. Every path ends in the
existing `TaskListModel.setCategory` / `TaskTree.setCategory`, so BC-CAT-3 (subtasks follow, one undo step) holds.
⌥ keys are hidden `keyboardShortcut` buttons in `MenuBarContent` routed through `TaskListModel.handle`, like ⌘D.

**Tech Stack:** Swift 6, SwiftUI, XCTest; no new dependencies.

**Spec:** `docs/superpowers/specs/2026-12-08-quick-category-design.md`

## Global Constraints

- Branch `feature/quick-category` off `main`. Never `git add -A`; commit explicit paths. Never commit
  `TrellisTests/WindowCaptureTests.swift` (the user's uncommitted change).
- Zero warnings: `swift test --package-path Packages/TrellisCore -Xswiftc -warnings-as-errors` and
  `xcodebuild -project Trellis.xcodeproj -scheme Trellis -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO SWIFT_TREAT_WARNINGS_AS_ERRORS=YES test`.
- New files → `xcodegen generate`, commit `Trellis.xcodeproj`.
- Strings in `Localizable.xcstrings`, sentence case. Logs never contain titles or category names.
- Each behaviour change updates BEHAVIOR_CONTRACTS, CHANGELOG `Unreleased`, and affected docs in the same task or Task 5.
- Commits: Conventional Commits ending `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Review Focus

1. `#` typed for real text (`C#`, `#1`, `Issue #42`, `a#Work`) — must stay untouched; tests in Task 1.
2. ⌥ digits while typing in any field (title, draft, notes, search) must type ¡™£ etc., not set a category; Task 3 test
   asserts `handle` returns false with `textFieldFocused: true`, and the hidden buttons are disabled while
   `model.isEditingText || model.isSearching || model.isShowingHidden`.
3. Rename that only re-adds the same title plus a tag (`"Milk #Work"` on a task titled "Milk") must still set the
   category (title unchanged ≠ no-op); Task 2 test.
4. Category renamed/deleted between typing and Return — parse runs at commit against the current catalog; Task 2
   test with a deleted category leaves the text as typed.
5. Tab in a title field with no suggestions keeps its current behaviour (falls through); Task 2 test.

---

### Task 1: `CategoryTag` parser (domain)

**Files:**
- Create: `Packages/TrellisCore/Sources/TrellisDomain/Services/CategoryTag.swift`
- Test: `Packages/TrellisCore/Tests/TrellisDomainTests/CategoryTagTests.swift`

**Interfaces:**
- Produces:
  ```swift
  public enum CategoryTag {
      public struct Parsed: Equatable, Sendable { public let title: String; public let categoryID: UUID? }
      /// Removes every matched `#Name` and returns the last match's id. No match, or a title that would be empty →
      /// `Parsed(title: text, categoryID: nil)` with `text` unchanged.
      public static func parse(_ text: String, categories: [Category]) -> Parsed
      /// Categories (in the given order, max `limit`) whose name starts with the partial tag at the end of `text`;
      /// empty when the text doesn't end in a partial tag.
      public static func suggestions(for text: String, categories: [Category], limit: Int = 5) -> [Category]
      /// Replaces the partial tag at the end of `text` with "#<name> ".
      public static func complete(_ text: String, with category: Category) -> String
  }
  ```

Rules (from the spec): a tag starts with `#` at index 0 or after whitespace. A match is a category name compared
with `.caseInsensitive` (as `CategoryCatalog` compares), followed by end of text, whitespace or punctuation (any
character that is not a letter or digit). Longest matching name wins. A removed tag takes the whitespace before it with it (so "Call Sam #work." →
"Call Sam."), and remaining runs are collapsed; `parse` returns the title already passed through `TitleNormalizer.normalize`
when a tag matched. Partial tag (suggestions/complete) = text after the last word-start `#`, containing no `#`;
`"#"` alone suggests the first `limit` categories; a partial with a trailing space that isn't a name prefix → none.

- [ ] **Step 1: Write the failing tests** (`work`, `personal`, `side = "Side projects"`, `sideline = "Side"` fixtures)

```swift
func test_parse_tagAtEnd_setsCategoryAndRemovesTag()      // "Buy milk #work" → ("Buy milk", work)
func test_parse_tagAtStartAndMiddle()                     // "#Work buy milk" → ("buy milk", work); "Buy #work milk" → ("Buy milk", work)
func test_parse_nameWithSpaces_longestWins()              // "Plan #side projects" → ("Plan", side); "Plan #Side" → ("Plan", sideline)
func test_parse_trailingPunctuation()                     // "Call Sam #work." → ("Call Sam.", work)
func test_parse_noMatch_keepsTextExactly()                // "Fix #1 bug", "Learn C#", "Issue #42", "a#Work" → title unchanged, nil
func test_parse_prefixOfLongerWord_noMatch()              // "#Workshop prep" → unchanged, nil
func test_parse_severalTags_lastWinsAllRemoved()          // "A #work #personal" → ("A", personal)
func test_parse_onlyTag_leavesTextAlone()                 // "#Work" → ("#Work", nil)
func test_suggestions_partialAtEnd_prefixMatchesInOrder() // "Buy #s" → [side, sideline] in given order; "Buy #" → first 5
func test_suggestions_noPartialTag_isEmpty()              // "Buy milk", "Buy #work done", "C#" → []
func test_complete_replacesPartial()                      // complete("Buy #wo", work) == "Buy #Work "
```

- [ ] **Step 2: Run** `swift test --package-path Packages/TrellisCore --filter CategoryTagTests` — Expected: build
  fails, `CategoryTag` not found.
- [ ] **Step 3: Implement `CategoryTag`** per the rules above.
- [ ] **Step 4: Run** the filter, then the whole core suite with `-Xswiftc -warnings-as-errors` — Expected: all pass.
- [ ] **Step 5: Commit** `feat(domain): parse #category tags in titles`.

### Task 2: Tags on create and rename, suggestions, Tab

**Files:**
- Modify: `Trellis/Presentation/ViewModels/TaskListModel.swift` (`createTask(from:)`, `commitTitle`)
- Create: `Trellis/Presentation/ViewModels/TaskListModel+Tags.swift`
- Create: `Trellis/Presentation/Components/TagSuggestionsRow.swift`
- Modify: `Trellis/Presentation/Components/DraftRowView.swift`, `Trellis/Presentation/Components/TaskRowView.swift`
  (title `TextField`: `.onKeyPress(.tab) { onTab() ? .handled : .ignored }`), `Trellis/Presentation/Views/TaskListView.swift`
  (insert `TagSuggestionsRow` directly under the draft row or the row being renamed when suggestions aren't empty)
- Test: `TrellisTests/TaskListTagTests.swift`

**Interfaces:**
- Consumes: `CategoryTag.parse/suggestions/complete` (Task 1); `store.catalog.ordered`.
- Produces on `TaskListModel`:
  `var tagSuggestions: [TrellisDomain.Category]` (for the draft text when a draft is open, else the editing title text);
  `func acceptTagSuggestion(_ category: TrellisDomain.Category)` (rewrites the draft or editing text via `complete`);
  `func acceptFirstTagSuggestion() -> Bool` (false when none — Tab falls through).

Behaviour: `createTask` parses first; a tag's category beats the parent's and the filter's. `commitTitle` parses;
when a tag matched, rename (if the title changed) and `setCategory` run in **one** `store.mutateTasks` (one undo
step). `TagSuggestionsRow`: horizontal chips (CategoryDot + name, `.callout`), indented to the row's title, max 5;
a chip click calls `acceptTagSuggestion`. Ruling recorded: spec says "small list"; a one-line chip strip fits the
popover width and the list rows better.

- [ ] **Step 1: Write failing tests**

```swift
func test_draftWithTag_getsCategory_overParentAndFilter()   // parent Personal, filter Ideas, "Sub #work" → title "Sub", Work
func test_renameWithTag_setsTaskAndSubtasks_oneUndoStep()   // rename "Plan #work" → title "Plan", parent+child Work; undo → both back, title back
func test_renameSameTitlePlusTag_stillSetsCategory()        // "Milk" → commit "Milk #work" → Work, title "Milk"
func test_tagForDeletedCategory_keepsTextAsTyped()          // delete Work, commit "X #Work" → title "X #Work", nil
func test_tagSuggestions_followDraftText_andAcceptCompletes() // draft "Buy #wo" → [Work]; accept → draft text "Buy #Work "
func test_acceptFirstTagSuggestion_noSuggestions_returnsFalse()
```

- [ ] **Step 2: Run** `xcodebuild … test -only-testing:TrellisTests/TaskListTagTests` — Expected: build fails (missing API).
- [ ] **Step 3: Implement** model changes, `TagSuggestionsRow`, Tab handling, list insertion; `xcodegen generate`.
- [ ] **Step 4: Run** the filtered tests, then the full app suite — Expected: `** TEST SUCCEEDED **`, no warnings.
- [ ] **Step 5: Commit** `feat(categories): #category in titles with suggestions` (include `Trellis.xcodeproj`).

### Task 3: ⌥1…⌥9 and ⌥0

**Files:**
- Modify: `Trellis/Presentation/ViewModels/TaskListModel+Keyboard.swift` (add `case setCategory(Int)` to `KeyCommand`;
  handle after the `textFieldFocused` guard: `guard let row = selectedRow, !row.isContextOnly`; index 0 → nil,
  1…9 → `categories[index - 1]` if it exists else return false; call `setCategory`)
- Modify: `Trellis/App/MenuBar/MenuBarContent.swift` `shortcuts`: `ForEach(0...9)` hidden buttons
  `.keyboardShortcut(KeyEquivalent(Character("\(n)")), modifiers: .option)`, `.disabled(model.isEditingText || model.isSearching || model.isShowingHidden)`
- Modify: `Trellis/Presentation/Views/Settings/ShortcutsSettingsView.swift` Tasks section: `Shortcut(keys: "⌥1…⌥9 / ⌥0", action: "Set a category (Settings order) / no category")` after ⌘D
- Test: `TrellisTests/TaskListKeyboardTests.swift`, `TrellisTests/SettingsTests.swift` (if it asserts the shortcut list)

`isSearching`/`isShowingHidden` handlers return false for `.setCategory` (ruled: keep ⌥ keys to the outline).
Ruling recorded: spec asked for shortcut hints in the category menus; inline `Picker` items can't carry key
equivalents, so the hint lives in Settings → Shortcuts and the walkthrough only.

- [ ] **Step 1: Write failing tests**

```swift
func test_key_optionDigit_setsCategoryInSettingsOrder_andSubtasks()  // select parent; .setCategory(1) → ordered[0] on parent+child
func test_key_optionZero_clearsCategory()
func test_key_optionDigitBeyondCategories_doesNothing()               // 5 default categories; .setCategory(9) → false, unchanged
func test_key_optionDigit_ignoredWhileTextFieldFocused_andOnContextOnlyRow()
```

- [ ] **Step 2: Run** filtered tests — Expected: build fails (`setCategory` case missing).
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run** filtered, then full suite — Expected: pass.
- [ ] **Step 5: Commit** `feat(categories): ⌥1–⌥9 set a category, ⌥0 clears`.

### Task 4: Click the dot

**Files:**
- Modify: `Trellis/Presentation/Components/TaskRowView.swift`, `Trellis/Presentation/Components/CategoryDot.swift`
  (`columnWidth` 8 → 14), `Trellis/Presentation/Views/TaskListView.swift` (pass `categories: model.categories`,
  `onCategory: { model.setCategory(row.id, $0) }`)
- Test: `TrellisTests/RowPresentationTests.swift`

**Interfaces:**
- Produces in `TaskRowView`:
  ```swift
  enum CategoryButtonState: Equatable { case hidden, staticDot, dot, empty }
  static func categoryButtonState(style: CategoryIndicatorStyle, hasCategory: Bool, isHovered: Bool,
                                  isSelected: Bool, isContextOnly: Bool, isEditing: Bool) -> CategoryButtonState
  ```
  Rules: context-only or editing → `.staticDot` if style is `.trailingDot` and has a category, else `.hidden`.
  `.trailingDot`: category → `.dot`; none → `.empty` when hovered/selected, else `.hidden` (column still reserved).
  Other styles: hovered/selected → `.dot` or `.empty`; else `.hidden` (no reserved column).
  `.dot`/`.empty` render a borderless `Menu` (indicator hidden) whose content is `CategoryMenuContent(categories:current:onPick:)`;
  `.empty` draws a 7-pt `Circle().strokeBorder(.tertiary, lineWidth: 1)`. Help/accessibility label "Change category"
  (`.dot`) / "Add category" (`.empty`). Hit area = the 14-pt column × row height.

- [ ] **Step 1: Write failing test** `test_categoryButtonState_coversStylesHoverAndContextOnly` — a table over the
  rules above (at least: trailingDot+category idle → .dot; trailingDot none idle → .hidden; trailingDot none hovered
  → .empty; checkbox+category idle → .hidden; checkbox+category selected → .dot; leadingBar none hovered → .empty;
  contextOnly trailingDot+category hovered → .staticDot; editing checkbox+category → .hidden).
- [ ] **Step 2: Run** — Expected: build fails.
- [ ] **Step 3: Implement**; keep `RenderSnapshotTests` passing.
- [ ] **Step 4: Run** full suite — Expected: pass.
- [ ] **Step 5: Commit** `feat(categories): click a row's dot to set its category`.

### Task 5: Docs, walkthrough copy, manual test

**Files:** `docs/BEHAVIOR_CONTRACTS.md` (BC-CAT-3: three new paths + test names; BC-KEY-1: ⌥ keys; BC-HELP-1:
Organise copy), `Trellis/Presentation/Components/WalkthroughCard.swift` (Organise message → "Right-click a task to
set its priority, category or due date (⌘D), or to pin or hide it. For a category, click its dot, press ⌥1–⌥9, or
type #Work in the title."), `docs/UI_DESIGN_SYSTEM.md` (dot button, empty circle, suggestion chips),
`docs/TESTING.md` (ML-43: click the dot in all three styles; ⌥1/⌥0 with list focus and ⌥2 typing ™ in a title;
`#wo` + Tab, chip click, `C#` untouched), `docs/PRODUCT_REQUIREMENTS.md` FR-CAT-5, `CHANGELOG.md` Added,
`Localizable.xcstrings` (new strings).

- [ ] **Step 1:** Update docs and copy.
- [ ] **Step 2: Run** both suites — Expected: pass, no warnings.
- [ ] **Step 3: Commit** `docs: quick ways to set a category`.
