# Quicker ways to set a category — design (short)

User request 2026-12-08: "isn't there a easy way to setup the category … current thing is fine and keep that too but
better UX". Picked: click the dot, ⌥1…⌥9 keys, type #work in the title. Not picked: drag onto a filter chip.

## Intent

Today a category is set only from the context menu (Category ▸) or the details bar under the notes. Both take several
clicks. Add three faster paths; keep both existing ones unchanged. Every path calls the same `setCategory`, so the
BC-CAT-3 rule (a task's category is also set on all its subtasks; one undo step) applies everywhere.

## Approaches

- Click the dot (chosen): direct, visible, one click to the menu.
- ⌥1…⌥9 (chosen): fastest from the keyboard, invisible unless listed.
- #tag in the title (chosen): fastest while adding many tasks; biggest build; must not eat real `#` text.
- Drag onto a filter chip: rejected by the user (slow, conflicts with drag reorder).

## Design

### 1. Click the dot

- "Dot at the right" style: the dot column becomes a button that opens the same category menu as Category ▸
  ("No category" first, current one checked). A task without a category shows an empty circle there while the row
  is hovered or selected (like the calendar button). Hit area at least 16 pt wide × row height; the dots stay in
  their aligned column.
- "Checkbox colour" and "Bar at the left" styles: the same button appears in the dot column only while the row is
  hovered or selected (filled with the colour, or empty), so every style has the one-click path.
- Not on context-only rows or while the title is being edited. Help text "Change category" / "Add category".
  VoiceOver: a button with the same labels.

### 2. ⌥1…⌥9, ⌥0

- With the list focused and a selected task on screen: ⌥1 sets the 1st category in Settings order, … ⌥9 the 9th;
  ⌥0 sets No category. A number beyond the number of categories does nothing. Refused on context-only rows. Same
  focus rules as the other row keys (never inside a text field). Matched by physical key so ⌥ doesn't type ¡™£.
- The category menus show the shortcut next to the first nine entries and No category; Settings → Shortcuts lists it
  under Tasks; the walkthrough's Organise card mentions the dot and ⌥1–9.

### 3. #category in the title

- When a new task is created (Return) or a title is renamed, a `#` at the start of the title or after a space,
  followed by a category's name (compared as the catalog compares names: normalized, ignoring case) and then the end
  of the text, a space or punctuation, sets that category. Names with spaces work ("#Side projects"); the longest
  matching name wins. The matched tag is removed from the title.
- No match → the text stays exactly as typed (`#1`, `C#` stay). Several tags → the last one wins; all matched ones
  are removed. If removing tags would leave the title empty, nothing is removed and no category is set.
- A tag overrides the parent's category and the category filter at creation. On rename it sets the category on the
  task and its subtasks. Title and category change together as one undo step.
- Suggestions: while the caret sits in a `#word` at the end of the text, a small list under the row shows up to five
  matching categories (colour dot + name). Click one, or press Tab for the first, to complete it as "#Name ".
  Escape keeps its current meaning (cancel the edit).

## Out of scope

Drag to a chip; creating a new category from `#name`; tags in notes or search.

## Tests

- Dot: model-level test that the dot action sets the category; render snapshot of the empty circle on hover/selection.
- Keys: ⌥1 sets the first category (and subtasks), ⌥0 clears, ⌥9 with five categories does nothing, ignored in a text
  field and on context-only rows.
- Tag parser (domain, pure): match at start / after space; longest name; spaces in names; case-insensitive; trailing
  punctuation; no match keeps text; `C#` untouched; several tags → last wins; only-tag title left alone.
- Model: draft with tag gets the category over the parent's and the filter's; rename with tag sets task and subtasks
  in one undo step; suggestions list and Tab completion.
- Manual: ML-43 (click the dot in all three styles, ⌥ keys, typing #tags with suggestions).
