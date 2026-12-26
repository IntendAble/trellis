# UI design system

How Trellis looks, moves and speaks. Written with the project's `frontend-design` skill, translated to a native macOS menu bar utility. Where web-oriented advice conflicts with native conventions (custom typefaces, hero sections), native conventions win.

## 1. Subject and job

- **Subject:** a trellis — a light lattice that gives growing things structure without hiding them.
- **Audience:** someone mid-task on a Mac who needs to jot, find or tick something off in seconds.
- **Primary job of the popover:** show what is open, in its structure, and get out of the way.

## 2. Design plan

### First pass

- Color: system materials and semantic colors, plus one brand accent.
- Type: SF Pro text styles only.
- Layout: a single column outline with indentation, sections for Pinned and the main list.
- Principle: native and quiet.

### Review against generic defaults

| First-pass choice | Problem | Revision |
|---|---|---|
| Brand accent used for selection, buttons and checkboxes | Every menu bar todo app tints everything with one brand color; it also overrides the user's chosen macOS accent | Selection, focus rings and controls use the **system accent color** (the user's choice). The brand color is reserved for one thing: growth/progress (see §3) |
| Section headers "PINNED" / "TASKS" in tracked small caps | All-caps eyebrow labels are a template tell, and a header over the main list adds nothing | Pinned header in sentence case ("Pinned"), `.subheadline` semibold, secondary color. The main list has **no** header |
| Breadcrumbs joined with middle dots ("Work · Launch") | Template meta-string pattern | macOS path style with a chevron: "Work › Launch", matching Finder's path bar |
| Indentation as plain whitespace | Hierarchy hard to follow beyond level 2; nothing ties the look to the name | Hierarchy guides drawn as a fine lattice: the memorable element (§3) |
| Progress as a "3/5" pill on the right | Pills are SaaS-card chrome and add noise to every parent row | Progress is shown on the guide itself, plus a small ring only on collapsed parents (where the guide isn't visible) |
| Rounded "card" behind each task | Card stacks read as web dashboards | Rows sit directly on the popover material; separators only between sections |

### Final plan

**Color (base palette)**

| Token | Light | Dark | Use |
|---|---|---|---|
| `surface` | popover material (`.popover` / `NSVisualEffectView.Material.popover`) | same | popover background |
| `ink` | `labelColor` | `labelColor` | titles |
| `inkMuted` | `secondaryLabelColor` | `secondaryLabelColor` | breadcrumbs, counts, context rows, completed titles |
| `lattice` | `tertiaryLabelColor` | `tertiaryLabelColor` | hierarchy guides, ring tracks (separator color was nearly invisible on the dark popover) |
| `growth` | `#3F7D58` (sage green) | `#6FBF8E` | progress on guides and rings, app icon. Never used for text |
| `accent` | `controlAccentColor` | `controlAccentColor` | selection, focus, checkboxes, primary buttons |

**Accent colour setting** (BC-SET-1, user request 2026-12-12): popover views read `accent` and `growth` from `Theme` in the environment, never `Color.accentColor` directly. The default, System, is the table above. The other choices are an explicit user override of the rule in §1 and set both tokens to one colour (light/dark): Green `#3F7D58`/`#6FBF8E`, Blue `#2F6FB5`/`#6FA8E8`, Purple `#7A4FB0`/`#B392E6`, Pink `#B04A7A`/`#E890B8`, Orange `#B0601C`/`#F0A060`, Graphite `#5E6268`/`#A3A8AF`. Settings keeps the system accent.

Contrast: `growth` is used only for strokes ≥ 1.5 pt next to `lattice`, never as the only carrier of information (progress is also exposed through accessibility values and the ring's fraction tooltip).

**Category colors** (`CategoryColor` token → SwiftUI system color, which adapts to dark mode automatically): gray → `.gray`, red → `.red`, orange → `.orange`, yellow → `.yellow`, green → `.green`, mint → `.mint`, teal → `.teal`, blue → `.blue`, indigo → `.indigo`, purple → `.purple`, pink → `.pink`, brown → `.brown`.

**Type** — SF Pro through text styles so Dynamic Type and accessibility settings apply:

| Role | Style | Weight |
|---|---|---|
| Wordmark in header | `.headline` | semibold |
| Task title | `.body` | regular (root rows: medium) |
| Section header ("Pinned") | `.subheadline` | semibold, `inkMuted` |
| Breadcrumb, counts, footer | `.caption` | regular, `inkMuted` |
| Notes editor | `.callout` | regular |

Numerals in counts use `.monospacedDigit()` so they don't jitter.

**Spacing** — 4-pt base grid:

| Token | Value | Use |
|---|---|---|
| `space1` | 4 | icon-to-text gaps |
| `space2` | 8 | row vertical padding, chip padding |
| `space3` | 12 | popover side padding |
| `space4` | 16 | section gaps |
| `indent` | 14 | horizontal step per hierarchy level (reduced from 18 after manual testing) |
| `rowHeight` | 28 (min) | single-line row; grows with Dynamic Type. Row density (BC-SET-1) makes it 24 (Compact) or 34 (Roomy); views read `theme.rowHeight` |

**Corner radii by hierarchy** (not one radius everywhere): popover — system; selection highlight — 6; filter chips — capsule; inline editor field — 5; checkboxes — system.

**Layout:** a single left-aligned column. Width 360 pt. Height grows with content to 560 pt, then the list scrolls while the header, search and footer stay fixed.

**Principles**

1. The structure is the decoration. Nothing is drawn that doesn't express hierarchy, state or progress.
2. Respect the user's Mac: system accent color, system materials, system text sizes, Reduce Motion, Increase Contrast.
3. One memorable element — the lattice — and everything else quiet.
4. Keyboard first; the mouse is equally capable but never required.

## 3. The memorable element: the lattice

Each parent row's children are connected by a 1-pt vertical guide in `lattice` color, running from just under the parent's checkbox down to its last visible descendant, with a short horizontal tick into each child row — a light trellis.

**Growth:** the branch line into each *completed* direct child turns `growth`, so finished subtasks read at a glance. The guide also shows the parent's progress. A 1.5-pt `growth` stroke fills the guide from the top, covering `progress.fraction` of its length. A branch whose subtasks are all done shows a fully green guide; a new branch shows plain lattice. When a child is completed, the fill extends with a 0.25 s ease-out (instant under Reduce Motion).

**Collapsed parents** (guide not visible) show a 12-pt progress ring after the title: `lattice` track, `growth` arc. Expanded parents show no ring.

Rules: guides are drawn only for expanded parents; context rows draw guides in `lattice` only (no growth); guides never cross the pinned section or search results (those lists are flat with breadcrumbs).

## 4. Layout wireframes (360 pt)

### Default

```
┌────────────────────────────────────────┐
│ ⌗ Trellis                          ⚙︎   │  header: glyph + wordmark, settings menu
│ ┌────────────────────────────────────┐ │
│ │ 🔍 Search                          │ │  search field
│ └────────────────────────────────────┘ │
│ (All) Personal  Work  Projects  …   ⌄  │  category chips, overflow menu, filter/sort menu
│ ────────────────────────────────────── │
│ Pinned                                 │
│  ○ Renew passport        Personal › Admin
│  ○ Send invoice                        │
│ ────────────────────────────────────── │
│ ▾ ○ Launch website                 ‼︎  │  root, urgent mark
│   ├─ ◉ Write copy                      │  completed: struck, muted
│   ├─ ▸ ○ Build pages              ◔    │  collapsed parent: ring
│   └─ ○ Pick domain                ●    │  category dot
│ ▸ ○ Plan trip                     ◑    │
│   ○ Call Sam                           │
│                                        │
│ ────────────────────────────────────── │
│ ＋ New task                  Hidden (2) │  footer
└────────────────────────────────────────┘
```

The vertical guides in the sketch (├ └) are the lattice; the green fill isn't shown in ASCII.

### Empty (first launch, or no tasks)

```
│ ────────────────────────────────────── │
│                                        │
│          Nothing on your mind yet.     │
│   Press ⌘N or click New task to add    │
│              your first one.           │
│                                        │
```

### Empty filter result

```
│        No tasks match these filters.   │
│              [Clear filters]           │
```

### Search results

```
│ ┌────────────────────────────────────┐ │
│ │ 🔍 invoice                       ⓧ │ │
│ └────────────────────────────────────┘ │
│  ○ Send invoice                        │
│    Work › Clients                      │
│  ◉ Invoice template                    │
│    Work › Admin                        │
│ ────────────────────────────────────── │
│ 2 results                              │
```

No search results: "No tasks match "‹query›"."

### Hidden area (replaces the list in place)

```
│ ‹ Back                 Hidden tasks    │
│ ────────────────────────────────────── │
│  Old ideas                 Restore  ⋯  │  ⋯ → Delete…
│    Ideas                               │
│  Gift list                 Restore  ⋯  │
│    Personal › December                 │
```

Empty: "No hidden tasks. Hide a task from its menu to tuck it away here."

### Inline editor (opens under the selected row)

```
│ ▾ ○ Launch website                 ‼︎  │
│   ┌──────────────────────────────────┐ │
│   │ Notes                            │ │  multi-line, .callout
│   │                                  │ │
│   └──────────────────────────────────┘ │
│   Priority [Urgent ⌄]  Category [Work ⌄]
│   [Pin]  [Hide]                 [Done] │
```

### Delete confirmation (inline bar replacing the footer)

```
│ ────────────────────────────────────── │
│ Delete "Plan trip" and 6 subtasks?     │
│ You can undo this with ⌘Z.             │
│                     [Cancel] [Delete]  │  ← Delete is destructive (red); Return confirms, Escape cancels
```

Inline rather than a system alert: alerts and dialogs shown from the transient popover can dismiss it.

### Launch failure

```
│        Trellis couldn't open your      │
│              task data.                │
│  ~/Library/Application Support/Trellis/│
│  Trellis.store                         │
│      [Show in Finder]  [Quit Trellis]  │
```

### Settings window (standard macOS Settings, toolbar tabs)

```
[ General ] [ Categories ] [ Notifications ] [ Shortcuts ] [ About ]

General
  Appearance        (System) Light  Dark
  Open at login                      ◯
  ───
  Completed tasks   [Show in place ⌄]
  Default sort      [Custom order ⌄]
  Category colour   [Dot at the right ⌄]
  ───
  Menu bar count    [Due today and overdue ⌄]

Categories
  ┌──────────────────────────────────────┐
  │ ≡ ● 👤 Personal                       │  drag handle, color, symbol, name (inline rename)
  │ ≡ ● 💼 Work                           │
  └──────────────────────────────────────┘
  [＋] [－]
```

## 5. Components

Every component below lives in `Trellis/Presentation/Components/` and reads tokens from `Trellis/Presentation/DesignSystem/`.

### Task row

- **Anatomy:** disclosure triangle (parents only, otherwise spacer) · checkbox · title · trailing marks (priority mark in a 12-pt column, set as caption text so it shares the date's center line; due date label — or, with no date, a `calendar` button while hovered or selected — notes icon, progress ring when collapsed, category dot column). The category colour may instead tint the checkbox or appear as a bar at the left edge (see Category indicator). The popover background is the opaque window background, not the translucent menu bar material.
- **States:** default; hover (subtle `.quaternary` fill); selected (`accent` highlight, radius 6); editing (title becomes a text field); completed (strikethrough, `inkMuted`); context-only (`inkMuted`, checkbox disabled, not selectable); drop target (the table's insertion gap where the row will land; the target level follows the pointer's x; forbidden drop shows no gap and a "not allowed" cursor; the accent line indented to the target level is to come back, ADR 0011).
- **Keyboard:** see §7.
- **Accessibility:** label = title; value = "Completed" / "Not completed", then priority ("High priority"), category name and due date ("due 5 December 2026", ", overdue"), then "subtasks done: 3 of 5, level n" for parents; traits: button; custom actions for the context menu items.

### Nested task row

The task row at depth ≥ 2: leading inset = `(depth − 1) × indent`, plus the lattice guide and tick. Accessibility adds "Level n".

### Lattice guide

Drawn by the list container (not each row) so the guide is continuous. Inputs: the parent's visible-descendant span and `progress.fraction`.

### Priority indicator

None → nothing. Low → `arrow.down` in `inkMuted`. Medium → `minus` in `inkMuted`. High → `exclamationmark` in `.orange`. Urgent → `exclamationmark.2` in `.red`. Always paired with an accessibility label ("High priority").

### Category indicator

Three styles, chosen in Settings → General → "Category colour": **Dot at the right** (default) — a 7-pt dot in a 16-pt column reserved at the far right of every row (the column is also the dot button's hit area, drawn as a 16 × 16 image so the AppKit button really is that big: a borderless menu with the same items as Category ▸; with no category, an empty 7-pt ring in tertiary label colour while hovered or selected; in the other two styles the button shows in that column only while hovered or selected; both drawn as bitmaps because menu labels drop SwiftUI shapes), so dots, dates and marks line up like Finder's tags column; **Checkbox colour** — the checkbox ring (and the filled check when completed) in the category color instead of tertiary/accent; **Bar at the left** — a 3-pt capsule at the row's left edge, the full row height minus 8 pt, at every depth. All at 50% opacity on completed and context-only rows (the checkbox style keeps full colour once checked). In menus (Category ▸, details bar): a non-template 10-pt dot bitmap + name, because menus draw SF Symbols and SwiftUI shapes as monochrome templates. Finder's inline row of circles in the context menu was not tried (menus can't be checked offscreen); revisit after hand testing. `#tag` suggestions: up to five capsule chips (dot + name, callout, 12% secondary fill) in one line under the row being typed, aligned with its title. In Settings: color chosen from a popover of 12 circles, icon from a popover grid of 40 curated symbols.

### Pinned section

Header "Pinned" (`.subheadline` semibold, secondary) with a chevron that collapses it (remembered); flat rows: checkbox, title (one line), breadcrumb under it (`.caption`, `inkMuted`, "›" separators, truncating in the middle), priority mark and due label. Titles start at the same x as root titles. Scrolls on its own above 168 pt; a divider separates it from the list. Clicking a row reveals and selects the task in the list; its context menu has Unpin and Hide. Hidden when no pinned tasks are visible.

### Search field

Plain `TextField` in a 5-pt rounded box (`controlBackgroundColor`, separator border, accent border while focused) with a magnifying glass and a clear button; placeholder "Search" ("Search hidden tasks" in the Hidden area). Cmd+F focuses it; ↑/↓ move the highlighted result, Return opens it; Escape clears, then a second Escape returns focus to the list. Results reuse the pinned row (checkbox, title, breadcrumb, priority, due), highlighted row = selection fill, and a `.caption` count under them.

### Filter bar

Category chips (capsule, selected = `accent` fill at 15% opacity with `accent` text) and a trailing filter and sort menu. Chips show the category's symbol in its colour; "All" first, "No category" last; the strip scrolls sideways and fades out over its last 16 pt. The menu (`line.3.horizontal.decrease.circle`) holds Priority, Show, "Due today and overdue", Sort by; it fills while a priority, completion or due filter is on, turns accent while sorting is not Custom, and offers "Clear filters" while any filter is on. Hidden while searching and in the Hidden area.

### Due chip

In the header before the settings button, when tasks are due today or overdue: "3 due" (also while the Due filter is on, even at 0) in `.caption` medium with monospaced digits, red text on a 12% red capsule; filled red with white text while the Due filter is on. Click toggles the filter.

### Notice

The error banner's layout with `info.circle` and a secondary tint, for hints such as "Switch to Custom order to rearrange"; it sits under the divider above the list and closes after 6 s.

### Walkthrough card

First-start help (BC-HELP-1) at the top of the list area, inset `space2`, padding `space3`, growth tint at 8% behind it, radius `selectionRadius + 2`. A growth-coloured SF Symbol, a semibold callout title and a secondary callout line; below, 5 pt step dots (current in growth, others lattice), then Skip (borderless, secondary), Back and Next / Done (small, prominent). No keyboard shortcuts: Return and the arrows stay with the list.

### Empty states

Centered `.callout` text in `inkMuted`, one sentence of direction, optional single button. Copy in §6.

### Context menu

Right-clicking a row selects it first. Order: Add subtask · Edit · Notes · Priority ▸ · Category ▸ · Due date… · Pin / Unpin · Hide · Indent · Outdent · Delete… (destructive, last, separated). Items that are unavailable are disabled, not removed, so the menu keeps its shape.

### Task editor (inline)
Opens under the row. Notes box, then a details bar (`.callout`, secondary): "Priority: ‹level›" and "Category: ‹name›" borderless menus, the category's dot beside its menu; a second line holds borderless "Pin"/"Unpin" (`pin` / `pin.slash`) and "Hide" (`eye.slash`) buttons. The notes box grows with its text up to six lines, has a "Notes" placeholder, starts at the same x as the task's title (`Tokens.titleX`), and has no Done button: Escape, ⌘I, the row's notes icon, a click elsewhere, closing the popover or quitting all save and close it.

### Notes indicator
Trailing icon on the row, shown only when the task has notes: `note.text`, accent-tinted while the editor is open. Click toggles the editor. Tasks without saved notes show no icon, even while their editor is open; notes are added with ⌘I or the context menu.

### Due date label and popover
Label: `.caption` with monospaced digits, after the priority mark; text per BC-DUE-2; `systemRed` when overdue and open, tertiary when completed or context-only, else secondary. It is a plain button that opens the popover (help "Change due date"). Without a date, an 11-pt `calendar` symbol in the same slot appears on hover or selection (help "Add due date"), accent-tinted while the popover is open.

Popover (260 pt wide, arrow to the slot): a row of small buttons Today · Tomorrow · Next week (each applies and closes), the graphical date picker, an "Add time" switch revealing a time picker, then "Remove date" (destructive, only when a date is set) and "Done" (default button). Changes apply on close as one undo step.

### Menu bar count
The menu bar item is the lattice glyph followed by the count in the system menu bar font with monospaced digits, template-coloured like the glyph; no number when the count is 0 or off.

### Hidden items

Replaces the pinned section and list. Top bar: "‹ Back" (borderless) at the left, "Hidden tasks" (`.subheadline` semibold, secondary) at the right. Rows: title and breadcrumb, then a borderless "Restore" and a "⋯" menu with "Delete…". Entered from the footer's trailing "Hidden (N)" (borderless, secondary), shown only when N > 0. Escape returns to the list.

### Settings

Standard `Settings` scene (480 × 480), `TabView` with toolbar tabs, `Form` with `.grouped` style. General tab, three sections: (1) "Appearance" segmented System / Light / Dark and an "Open at login" switch, with the approval row or error text under it; (2) "Completed tasks" (Show in place / Hide), "Default sort" (the sort menu's names), "Category colour" (Dot at the right / Checkbox colour / Bar at the left), with a footer explaining "N completed" and when the default sort applies; (3) "Menu bar count" (Due today and overdue / All open tasks / Off) with its footer. Shortcuts tab: grouped form, one `LabeledContent` per key, keys in monospaced secondary text. About tab: centred column — 72-pt app icon, name (`.title2` semibold), tagline, version, a short divider, licence line, storage line. Popover footer in Hide mode: trailing borderless secondary "N completed" / "Hide completed" before "Hidden (N)". Categories tab: a `List` with drag reordering, inline rename, symbol picker popover (curated grid of ~40 symbols), color menu with the 12 tokens. Notifications tab (grouped form): Reminders switch; Reminder 1–3 pickers; "Date-only tasks remind at" time picker; Sound picker with a play button; "Show task titles in notifications" switch with the lock-screen note; a Permission row ("Allowed", "Not allowed" + "Open System Settings", or "Trellis asks the first time you set a due date.").

### Error banner

Slim bar under the header: `exclamationmark.triangle` + one sentence + dismiss. Auto-dismisses after 6 s unless hovered.

## 6. Copy

- Sentence case everywhere ("New task", not "New Task").
- An action keeps one name through its flow: "Delete…" opens a dialog whose button is "Delete"; "Hide" goes to "Hidden tasks"; "Restore" brings it back.
- Errors say what happened and what to do, without apology:
  - Save failed: "Couldn't save your last change. Trellis reloaded your saved tasks."
  - Too deep: "Tasks can be nested up to 4 levels."
  - Duplicate category: "A category with this name already exists."
  - Can't rearrange: "Switch to Custom order to rearrange."
- Empty states invite an action (see §4).
- Counts use plural variants from the String Catalog ("1 subtask", "6 subtasks").
- No exclamation marks, no "Oops", no emoji.

## 7. Keyboard and focus

| Key | Focus | Action |
|---|---|---|
| Cmd+N | anywhere | new root task (category from active filter) |
| Cmd+Shift+N | row selected | new subtask |
| Cmd+F | anywhere | focus search |
| Return | row selected | edit title |
| Return | editing title | commit; when creating, commit and start a new sibling |
| Tab / Shift+Tab | row selected, no text field focused | indent / outdent |
| Space | row selected, no text field focused | toggle completion |
| ↑ / ↓ | list | move selection (skips context rows) |
| ← / → | row selected | collapse / expand (← on a child selects its parent) |
| Delete (⌫) or ⌘⌫ | row selected, no text field focused | delete (confirmation for parents) |
| ⌘I | row selected | open or close notes |
| ⌘D | row selected, no text field focused | open the due date popover |
| Shift+↑ / Shift+↓ | row selected, no text field focused | move the task up / down among its siblings |
| Cmd+Z / Cmd+Shift+Z | anywhere | undo / redo |
| Escape | editing → cancel; search → clear; otherwise | close popover |
| Cmd+, | anywhere | open Settings |

Focus rings use the system style. Opening the popover focuses the list with the previous selection restored.

## 8. Motion

- List changes (expand/collapse, add, delete, hide, restore, filter): rows that come or go fade while the others slide, 0.2 s `.snappy`, driven by the list of row ids; undo reverses it the same way.
- Completion: the checkbox symbol swaps with the system symbol transition. In *Hide* mode a completed top-level task stays with its branch, struck through, for 0.6 s, then fades away; completed subtasks of an open top-level task stay in place.
- Disclosure chevron rotates 0.2 s.
- No ambient or entrance animations. With Reduce Motion, list changes happen without animation (the Hide-mode pause stays, so the change is still visible).

## 9. Dark mode and contrast

- Only semantic colors and the paired `growth` values; no hard-coded grays.
- Test both appearances and Increase Contrast (guides become `labelColor` at 50%, growth stroke 2 pt).
- The popover has an opaque window background (not the translucent menu bar material), so text stays legible over any wallpaper.
- Increase Contrast is read from `colorSchemeContrast` by the lattice; everything else uses semantic colours that already adapt.

## 10. Menu bar glyph

An 18 × 18 pt template image: three vertical strokes crossed by two diagonals forming a small lattice, 1.5-pt strokes, square caps, optically centered. Rendered as a template so macOS tints it for light, dark and highlighted menu bars. The app icon (About window, Finder) uses the same lattice in `growth` on a soft neutral tile.
