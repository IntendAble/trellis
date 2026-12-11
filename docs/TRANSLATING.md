# Translating Trellis

Trellis shows its interface in the language of your Mac. Anyone fluent in a language can make it better; you don't
need to know Swift or Xcode.

The first translations were drafted by an AI model and still **need review by a native speaker**. If something reads
oddly in your language, please tell us — that's exactly the help we need.

## See Trellis in your language

Trellis follows the language order in **System Settings → General → Language & Region**. To change Trellis alone,
scroll to **Applications**, click **+**, choose Trellis and pick a language, then quit and reopen Trellis.

macOS has no system interface in Sinhala or Tamil, but you can still choose them: add the language under Preferred
Languages (or pick it for Trellis alone under Applications).

## Three ways to help

1. **Open an issue (easiest).** Use the [Translation](https://github.com/IntendAble/trellis/issues/new?template=translation.yml)
   form: the language, where in Trellis, the current text and your suggested text. A screenshot helps.
2. **Edit in Xcode.** Open `Trellis/Resources/Localizable.xcstrings` in Xcode, pick your language on the left, edit the
   text and tick it as reviewed (the checkmark), then open a pull request.
3. **Edit on GitHub in your browser.** Open
   [`Localizable.xcstrings`](https://github.com/IntendAble/trellis/blob/main/Trellis/Resources/Localizable.xcstrings),
   click the pencil, search for the English text, and change your language's `value`. Set its `state` to
   `"translated"` to mark it reviewed. GitHub offers to open a pull request for you.

   ```json
   "Hide notes" : {
     "localizations" : {
       "de" : {
         "stringUnit" : {
           "state" : "translated",
           "value" : "Notizen ausblenden"
         }
       }
     }
   }
   ```

   `needs_review` means a draft nobody has checked yet; `translated` means a native speaker approved it. Trellis shows
   both.

## Rules

- **Keep placeholders exactly.** `%@` is text (a name, a date), `%lld` is a number. Keep each one and their count. If
  your language needs a different word order, use numbered forms: `%2$@ … %1$@`. A test fails if a placeholder is lost.
- **Keep key symbols**: ⌘ ⇧ ⌥ ⌫ ⌦ ↑ ↓ ← →, and the "…" at the end of menu items that open a window.
- **Short.** The popover is 360 points wide. Buttons, menu items and filter chips should stay about as short as English.
- **Sentence case** where your language has capital letters ("Hide notes", not "Hide Notes"), plain verbs, no
  exclamation marks.
- **Don't translate "Trellis".** In `#Work` examples, translate the word after `#` to match your language's default
  category name.
- **Plurals.** Counts have one form per plural category of your language: one/other for most, one/few/many/other for
  Russian, Ukrainian and Polish, a single form for Japanese, Korean and Chinese. Xcode shows these as "Vary by plural".
- **Use the words macOS uses** in your language for Settings, Login Items, Notifications, Undo, and so on.
- The comment next to a string explains its meaning when the English is ambiguous (e.g. "Hide" is a command).

## Status

| Language | State | Reviewer |
|---|---|---|
| German (de) | needs review | — |
| French (fr) | needs review | — |
| Spanish (es) | needs review | — |
| Italian (it) | needs review | — |
| Portuguese – Brazil (pt-BR) | needs review | — |
| Japanese (ja) | needs review | — |
| Korean (ko) | needs review | — |
| Chinese Simplified (zh-Hans) | needs review | — |
| Chinese Traditional (zh-Hant) | needs review | — |
| Dutch (nl) | needs review | — |
| Russian (ru) | needs review | — |
| Polish (pl) | needs review | — |
| Turkish (tr) | needs review | — |
| Swedish (sv) | needs review | — |
| Ukrainian (uk) | needs review | — |
| Hindi (hi) | needs review | — |
| Sinhala (si) | needs review | — |
| Tamil (ta) | needs review | — |

Reviewed a language? Add your GitHub handle here in your pull request if you'd like the credit.

## Adding a new language

Open an issue with the Translation form and choose "Other (a new language)". A maintainer adds the language to the
catalog and the checks (`LocalizationCatalogTests`), drafts or imports the strings, and you review them. Right-to-left
languages (Arabic, Hebrew) also need a layout pass first.

## For maintainers

- Strings come from the code. After changing user-visible text run `scripts/sync-strings.sh`; CI fails if the catalog
  doesn't match the code.
- Every key needs all languages in the same change (a test checks). Changing English text makes a new key, so its
  translations must be redone — copy can't silently go stale. Drafts are stored with state `needs_review`.
- `scripts/catalog_tool.py export` writes the keys, English text and comments to JSON for translators;
  `catalog_tool.py merge <catalog> <lang> <file>` writes a language back as `needs_review` and never overwrites an
  entry a reviewer marked `translated`.
