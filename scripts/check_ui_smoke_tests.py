#!/usr/bin/env python3
"""Static guard for the fast-tier UI smoke list (scripts/ui_smoke_tests.txt).

Every listed `Class/testName` must exist in ToothBrushHeroUITests, otherwise
`xcodebuild -only-testing` would quietly run fewer tests than intended.
"""
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
LIST_FILE = ROOT / "scripts" / "ui_smoke_tests.txt"
UI_TESTS = ROOT / "ToothBrushHeroUITests"


def smoke_entries(text: str) -> list[str]:
    entries = []
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].strip()
        if line:
            entries.append(line)
    return entries


def declared_tests() -> set[str]:
    """All `Class/testName` pairs declared in the UI test sources."""
    found: set[str] = set()
    for source in sorted(UI_TESTS.glob("*.swift")):
        current_class: str | None = None
        for line in source.read_text(encoding="utf-8").splitlines():
            class_match = re.match(r"\s*(?:final\s+)?class\s+(\w+)\s*:", line)
            if class_match:
                current_class = class_match.group(1)
                continue
            test_match = re.match(r"\s*func\s+(test\w+)\s*\(", line)
            if test_match and current_class:
                found.add(f"{current_class}/{test_match.group(1)}")
    return found


def main() -> int:
    if not LIST_FILE.is_file():
        print(f"FAIL: {LIST_FILE.relative_to(ROOT)} is missing", file=sys.stderr)
        return 1
    entries = smoke_entries(LIST_FILE.read_text(encoding="utf-8"))
    errors: list[str] = []
    if not entries:
        errors.append("the smoke list is empty")
    if len(set(entries)) != len(entries):
        errors.append("the smoke list contains duplicates")
    known = declared_tests()
    for entry in entries:
        if not re.fullmatch(r"\w+/test\w+", entry):
            errors.append(f"malformed entry (expected Class/testName): {entry!r}")
        elif entry not in known:
            errors.append(f"not found in ToothBrushHeroUITests: {entry}")
    if errors:
        for error in errors:
            print(f"FAIL: {error}", file=sys.stderr)
        return 1
    print(f"OK: {len(entries)} UI smoke tests exist")
    return 0


if __name__ == "__main__":
    sys.exit(main())
