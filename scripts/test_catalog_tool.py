"""Tests for catalog_tool.py: python3 -m unittest discover -s scripts -p 'test_*.py'"""
import json
import os
import tempfile
import unittest

import catalog_tool


def plural_entry(state):
    unit = lambda v: {"stringUnit": {"state": state, "value": v}}
    return {"variations": {"plural": {c: unit(f"{c} %lld") for c in ["one", "few", "many", "other"]}}}


class MergeTests(unittest.TestCase):
    def run_merge(self, catalog, lang, drafts):
        with tempfile.TemporaryDirectory() as tmp:
            path, src = os.path.join(tmp, "c.xcstrings"), os.path.join(tmp, "d.json")
            json.dump(catalog, open(path, "w"))
            json.dump(drafts, open(src, "w"))
            catalog_tool.merge(path, lang, src)
            return json.load(open(path))

    def test_reviewedPluralIsNeverOverwritten(self):
        catalog = {"sourceLanguage": "en", "strings": {"%lld tasks": {"localizations": {"ru": plural_entry("translated")}}}}
        draft = {"%lld tasks": {c: "draft %lld" for c in ["one", "few", "many", "other"]}}
        merged = self.run_merge(catalog, "ru", draft)
        self.assertEqual(merged["strings"]["%lld tasks"]["localizations"]["ru"], plural_entry("translated"))

    def test_reviewedStringIsNeverOverwritten_draftReplacesNeedsReview(self):
        catalog = {"sourceLanguage": "en", "strings": {
            "Hide": {"localizations": {"de": {"stringUnit": {"state": "translated", "value": "Ausblenden"}}}},
            "Show": {"localizations": {"de": {"stringUnit": {"state": "needs_review", "value": "Zeige"}}}}}}
        merged = self.run_merge(catalog, "de", {"Hide": "Verstecken", "Show": "Anzeigen"})
        self.assertEqual(merged["strings"]["Hide"]["localizations"]["de"]["stringUnit"]["value"], "Ausblenden")
        self.assertEqual(merged["strings"]["Show"]["localizations"]["de"]["stringUnit"],
                         {"state": "needs_review", "value": "Anzeigen"})


if __name__ == "__main__":
    unittest.main()
