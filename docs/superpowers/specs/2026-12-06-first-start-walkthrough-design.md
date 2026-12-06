# First-start walkthrough — design (short)

Approved in conversation 2026-12-06 ("go on" to the card proposal).

## Intent

New users open the popover and see an empty list with one hint. Most of Trellis (subtasks, the context menu, filters,
backups) is invisible until found. A short walkthrough on first start shows where things are, without adding data.

## Approaches

- **Coach card in the popover (chosen).** 5 short steps at the top of the list area; tasks stay usable underneath.
  No data created; dismissed once, comes back from the gear menu.
- Example tasks ("Getting started" with subtasks). Teaches by doing, but writes tasks the user must delete, and
  existing users upgrading would get them too. Rejected.
- Separate onboarding window. Un-menu-bar-like, heavier. Rejected.

## Design

- `WalkthroughModel` (`@MainActor @Observable`, app-owned so the step survives closing the popover). `step: Step?`
  (nil = not showing). Shown at launch unless `SettingsKeys.walkthroughSeen` is true. Everyone who hasn't finished
  or skipped it sees it once, existing users included.
- Steps: Welcome, Add tasks, Organise, Find, Keep a copy. Buttons: Skip (all but last), Back (not on first),
  Next / Done. Skip and Done set `walkthroughSeen`. Closing the popover or quitting midway keeps it for next time.
- Gear menu "Show walkthrough" restarts from Welcome (does not clear the flag until dismissed again; it's already set).
- Shown only when the store is ready. List/search/hidden areas shrink by the card's measured height so the popover
  keeps its 560 pt maximum.
- No keyboard shortcuts on the card (Return and arrows belong to the list). VoiceOver: card is one container,
  "Step n of 5".
- Copy (sentence case, plain verbs, local-only claim but no encryption claim).

## Tests

`WalkthroughTests`: first launch shows Welcome; Next/Back move and stop at the ends; Done and Skip mark seen and the
next launch shows nothing; closing midway shows it again next launch; restart shows Welcome. Manual: ML-41.
