#!/usr/bin/env python3
"""Helpers for Trellis/Resources/Localizable.xcstrings, writing JSON the way Xcode does.

  catalog_tool.py prune <catalog>                    delete strings marked stale (no longer in code)
  catalog_tool.py export <catalog> <out.json>        keys, English, comments, plural flags, for translators
  catalog_tool.py merge <catalog> <lang> <in.json>   write one language's drafts with state needs_review
"""
import json
import re
import sys

PLURAL_CATEGORIES = {
    "ru": ["one", "few", "many", "other"], "uk": ["one", "few", "many", "other"],
    "pl": ["one", "few", "many", "other"],
    "ja": ["other"], "ko": ["other"], "zh-Hans": ["other"], "zh-Hant": ["other"],
}
DEFAULT_PLURALS = ["one", "other"]


def load(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def save(path, catalog):
    # Xcode's own format: 2-space indent, " : " separators, sorted keys, trailing newline.
    text = json.dumps(catalog, ensure_ascii=False, indent=2, separators=(",", " : "), sort_keys=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text + "\n")


def english(key, entry):
    """The English text: the key, or its plural variations."""
    en = entry.get("localizations", {}).get("en", {})
    plural = en.get("variations", {}).get("plural")
    if plural:
        return {cat: unit["stringUnit"]["value"] for cat, unit in plural.items()}
    unit = en.get("stringUnit")
    return unit["value"] if unit else key


def prune(path):
    catalog = load(path)
    strings = catalog["strings"]
    for key in [k for k, v in strings.items() if v.get("extractionState") == "stale"]:
        del strings[key]
    save(path, catalog)


def export(path, out):
    catalog = load(path)
    rows = {}
    for key, entry in catalog["strings"].items():
        if entry.get("shouldTranslate") is False:
            continue
        rows[key] = {"english": english(key, entry), "comment": entry.get("comment", "")}
    with open(out, "w", encoding="utf-8") as f:
        json.dump(rows, f, ensure_ascii=False, indent=2, sort_keys=True)


def reviewed(localization):
    """True when a native speaker approved this localization: its string or any plural form is "translated"."""
    units = [localization.get("stringUnit", {})]
    units += [form.get("stringUnit", {}) for form in localization.get("variations", {}).get("plural", {}).values()]
    return any(unit.get("state") == "translated" for unit in units)


def merge(path, lang, src):
    catalog = load(path)
    drafts = load(src)
    needed = PLURAL_CATEGORIES.get(lang, DEFAULT_PLURALS)
    for key, value in drafts.items():
        entry = catalog["strings"].get(key)
        if entry is None:
            sys.exit(f"{lang}: unknown key {key!r}")
        if reviewed(entry.get("localizations", {}).get(lang, {})):
            continue  # a reviewer's translation (plain or any plural form) is never overwritten by a draft
        if isinstance(value, dict):
            missing = [c for c in needed if c not in value]
            if missing:
                sys.exit(f"{lang}: {key!r} lacks plural forms {missing}")
            loc = {"variations": {"plural": {
                c: {"stringUnit": {"state": "needs_review", "value": value[c]}} for c in needed}}}
        else:
            loc = {"stringUnit": {"state": "needs_review", "value": value}}
        entry.setdefault("localizations", {})[lang] = loc
    save(path, catalog)


if __name__ == "__main__":
    command, *args = sys.argv[1:]
    {"prune": prune, "export": export, "merge": merge}[command](*args)
