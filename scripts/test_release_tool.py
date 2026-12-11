"""Tests for release_tool.py: python3 -m unittest discover -s scripts -p 'test_*.py'"""
import os
import tempfile
import unittest

import release_tool

PROJECT = """settings:
  base:
    MARKETING_VERSION: 1.2.0
    CURRENT_PROJECT_VERSION: 1
"""

CHANGELOG = """# Changelog

## [Unreleased]

## [1.2.0] - 2026-12-11

### Added

- Thing one.

## [1.1.0] - 2026-11-01

- Older.

## [0.9.0] - not yet tagged

- Draft.

[Unreleased]: https://example.com/compare/v1.2.0...HEAD
[1.2.0]: https://example.com/releases/tag/v1.2.0
"""


class ReleaseToolTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.project = os.path.join(self.tmp.name, "project.yml")
        self.changelog = os.path.join(self.tmp.name, "CHANGELOG.md")
        open(self.project, "w").write(PROJECT)
        open(self.changelog, "w").write(CHANGELOG)

    def tearDown(self):
        self.tmp.cleanup()

    def check(self, tag):
        return release_tool.check_version(tag, self.project, self.changelog)

    def test_checkVersion_matchingTagAndDatedSection_passes(self):
        self.assertEqual(self.check("v1.2.0"), [])

    def test_checkVersion_tagDiffersFromProject_fails(self):
        problems = self.check("v1.1.0")
        self.assertTrue(any("MARKETING_VERSION is 1.2.0" in p for p in problems), problems)

    def test_checkVersion_tagWithoutV_fails(self):
        self.assertTrue(any("vX.Y.Z" in p for p in self.check("1.2.0")))

    def test_checkVersion_sectionNotDated_fails(self):
        open(self.project, "w").write(PROJECT.replace("1.2.0", "0.9.0"))
        self.assertTrue(any("dated" in p for p in self.check("v0.9.0")))

    def test_checkVersion_noSection_fails(self):
        open(self.project, "w").write(PROJECT.replace("1.2.0", "2.0.0"))
        self.assertTrue(any("## [2.0.0]" in p for p in self.check("v2.0.0")))

    def test_checkVersion_prereleaseTag_usesBaseVersionSection(self):
        self.assertEqual(self.check("v1.2.0-beta.1"), [])

    def test_notes_lastSection_leavesOutLinkReferences(self):
        notes = release_tool.notes("0.9.0", self.changelog)
        self.assertIn("- Draft.", notes)
        self.assertNotIn("example.com", notes)

    def test_notes_containsOnlyThatSectionAndInstallHelp(self):
        notes = release_tool.notes("1.2.0", self.changelog)
        self.assertIn("- Thing one.", notes)
        self.assertNotIn("Older", notes)
        self.assertNotIn("## [1.2.0]", notes)
        self.assertIn("Apple silicon", notes)
        self.assertIn("Open Anyway", notes)


if __name__ == "__main__":
    unittest.main()
