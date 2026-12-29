#!/usr/bin/env python3
"""Fail when required docs/agent files are missing or a relative Markdown link is broken."""
import re
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
LINK = re.compile(r"!?\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")
SKIP_DIRS = {".git", ".build", "build", "node_modules"}
SCHEMES = ("http://", "https://", "mailto:", "#", "tel:")

# Files a new contributor or AI agent should always find. Keep this list stable
# and in sync with AGENTS.md and the README documentation section.
REQUIRED_FILES = (
    "README.md",
    "CONTRIBUTING.md",
    "CODE_OF_CONDUCT.md",
    "SECURITY.md",
    "CHANGELOG.md",
    "LICENSE",
    "AGENTS.md",
    "CLAUDE.md",
    ".github/copilot-instructions.md",
    "docs/architecture.md",
    "docs/requirements.md",
    "docs/development.md",
    "docs/testing.md",
    "docs/localization.md",
    "docs/privacy.md",
)


def markdown_files():
    for path in sorted(ROOT.rglob("*.md")):
        if not SKIP_DIRS.intersection(path.relative_to(ROOT).parts):
            yield path


def broken_links(path):
    in_fence = False
    for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if line.lstrip().startswith("```"):
            in_fence = not in_fence
            continue
        if in_fence:
            continue
        for target in LINK.findall(line):
            if target.startswith(SCHEMES):
                continue
            relative = unquote(target.split("#", 1)[0])
            if relative and not (path.parent / relative).exists():
                yield lineno, target


def main():
    missing = [relative for relative in REQUIRED_FILES if not (ROOT / relative).is_file()]
    for relative in missing:
        print(f"FAIL: required file missing -> {relative}", file=sys.stderr)

    failures = [
        f"{path.relative_to(ROOT)}:{lineno}: broken link -> {target}"
        for path in markdown_files()
        for lineno, target in broken_links(path)
    ]
    for failure in failures:
        print(failure, file=sys.stderr)
    if missing or failures:
        return 1
    print(
        f"OK: relative Markdown links resolve; {len(REQUIRED_FILES)} required "
        "docs/agent files present"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
