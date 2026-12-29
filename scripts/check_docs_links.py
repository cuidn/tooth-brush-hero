#!/usr/bin/env python3
"""Fail when a relative Markdown link or image in the repo's docs points to a missing file."""
import re
import sys
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
LINK = re.compile(r"!?\[[^\]]*\]\(([^)\s]+)(?:\s+\"[^\"]*\")?\)")
SKIP_DIRS = {".git", ".build", "build", "node_modules"}
SCHEMES = ("http://", "https://", "mailto:", "#", "tel:")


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
    failures = [
        f"{path.relative_to(ROOT)}:{lineno}: broken link -> {target}"
        for path in markdown_files()
        for lineno, target in broken_links(path)
    ]
    for failure in failures:
        print(failure, file=sys.stderr)
    if failures:
        return 1
    print("OK: relative Markdown links resolve")
    return 0


if __name__ == "__main__":
    sys.exit(main())
