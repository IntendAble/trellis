#!/usr/bin/env python3
"""Release helpers used by .github/workflows/release.yml (see docs/development/RELEASING.md).

  release_tool.py check-version vX.Y.Z   # tag matches project.yml and CHANGELOG has a dated section
  release_tool.py notes X.Y.Z            # release notes: that CHANGELOG section plus install help
"""
import re
import sys

TAG = re.compile(r"^v(\d+\.\d+\.\d+)(-[0-9A-Za-z.-]+)?$")

INSTALL = """
## Install

Download the disk image for your Mac — **Apple silicon** (M1 and later) or **Intel** — open it and drag Trellis to Applications. Not sure which? Apple menu → About This Mac: "Chip" means Apple silicon, "Processor" means Intel. Requires macOS 14 Sonoma or later.

These builds aren't notarized by Apple, so the first time you open Trellis macOS says it can't check it. Close that message (don't move Trellis to the Bin), open System Settings → Privacy & Security, scroll down and click **Open Anyway** next to the message about Trellis, then confirm. You only need to do this once. Each disk image has a `.sha256` checksum next to it.
"""


def marketing_version(project_path):
    match = re.search(r"^\s*MARKETING_VERSION:\s*\"?([^\s\"]+)", open(project_path).read(), re.M)
    return match.group(1) if match else None


def section(version, changelog_path):
    """(heading line, body) of the CHANGELOG section for `version`, or None."""
    text = open(changelog_path).read()
    match = re.search(rf"^## \[{re.escape(version)}\][^\n]*\n(.*?)(?=^## \[|^\[[^\]]+\]: |\Z)", text, re.M | re.S)
    if not match:
        return None
    return match.group(0).splitlines()[0], match.group(1).strip()


def check_version(tag, project_path, changelog_path):
    """Problems that stop `tag` from being released; empty when it can be."""
    match = TAG.match(tag)
    if not match:
        return [f"Tag {tag!r} isn't vX.Y.Z (or vX.Y.Z-suffix for a pre-release)."]
    version = match.group(1)
    problems = []
    project = marketing_version(project_path)
    if project != version:
        problems.append(f"project.yml MARKETING_VERSION is {project}, tag says {version}.")
    found = section(version, changelog_path)
    if not found:
        problems.append(f"CHANGELOG.md has no '## [{version}]' section.")
    elif not re.search(r"\d{4}-\d{2}-\d{2}", found[0]):
        problems.append(f"CHANGELOG.md section '{found[0]}' isn't dated (YYYY-MM-DD).")
    return problems


def notes(version, changelog_path):
    found = section(version, changelog_path)
    body = found[1] if found else ""
    return f"{body}\n{INSTALL}"


def main(argv):
    if len(argv) == 3 and argv[1] == "check-version":
        problems = check_version(argv[2], "project.yml", "CHANGELOG.md")
        for problem in problems:
            print(f"error: {problem}", file=sys.stderr)
        return 1 if problems else 0
    if len(argv) == 3 and argv[1] == "notes":
        version = TAG.match(argv[2]).group(1) if TAG.match(argv[2]) else argv[2]
        print(notes(version, "CHANGELOG.md"))
        return 0
    print(__doc__, file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv))
