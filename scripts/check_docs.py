#!/usr/bin/env python3
"""Documentation checks (#17).

Fails when
- a required docs/agent file is missing,
- a relative Markdown link is broken,
- a document in docs/ (or an ADR) is not listed in docs/README.md (or docs/adr/README.md),
- a Markdown file still refers to a removed path.
"""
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
    "ROADMAP.md",
    "docs/README.md",
    "docs/adr/README.md",
    "docs/architecture.md",
    "docs/requirements.md",
    "docs/development.md",
    "docs/testing.md",
    "docs/localization.md",
    "docs/privacy.md",
)


# Paths that were renamed or removed; mentioning them means a stale reference.
REMOVED_PATHS = ("test-plan.md", "check_docs_links.py")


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


def unindexed():
    """Yield docs that the index files do not mention."""
    for folder, index in (("docs", "docs/README.md"), ("docs/adr", "docs/adr/README.md")):
        text = (ROOT / index).read_text(encoding="utf-8")
        for path in sorted((ROOT / folder).glob("*.md")):
            relative = path.relative_to(ROOT / folder).as_posix()
            if path.name != "README.md" and relative not in text:
                yield f"{index}: does not list {path.relative_to(ROOT)}"


def stale_references():
    for path in markdown_files():
        if path.name == "CHANGELOG.md":
            continue
        for lineno, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            for removed in REMOVED_PATHS:
                if removed in line:
                    yield f"{path.relative_to(ROOT)}:{lineno}: stale reference to {removed}"


def main():
    missing = [relative for relative in REQUIRED_FILES if not (ROOT / relative).is_file()]
    for relative in missing:
        print(f"FAIL: required file missing -> {relative}", file=sys.stderr)

    failures = [
        f"{path.relative_to(ROOT)}:{lineno}: broken link -> {target}"
        for path in markdown_files()
        for lineno, target in broken_links(path)
    ]
    failures += list(unindexed()) + list(stale_references())
    for failure in failures:
        print(f"FAIL: {failure}" if not failure.startswith("FAIL") else failure, file=sys.stderr)
    if missing or failures:
        return 1
    print(
        f"OK: relative Markdown links resolve; {len(REQUIRED_FILES)} required "
        "docs/agent files present"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
