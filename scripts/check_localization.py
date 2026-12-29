#!/usr/bin/env python3
"""Validate the String Catalog and scan app source for missing keys.

Checks:
- Localizable.xcstrings declares English source and non-empty German and
  Simplified Chinese translations for every key.
- InfoPlist.xcstrings localizes CFBundleDisplayName in German and Chinese.
- Info.plist declares en/de/zh-Hans and English as development region.
- Every literal user-visible key used in the app sources exists in the
  String Catalog (interpolated strings are skipped; they are built through
  String(format:) and their format keys are checked separately).
"""
from __future__ import annotations

import json
import plistlib
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "ToothBrushHero"
CATALOG_PATH = APP / "Resources" / "Localizable.xcstrings"
INFO_CATALOG_PATH = APP / "Resources" / "InfoPlist.xcstrings"
INFO_PLIST_PATH = APP / "Info.plist"
REQUIRED_LANGUAGES = ("de", "zh-Hans")


def fail(message: str) -> None:
    print(f"FAIL: {message}", file=sys.stderr)
    sys.exit(1)


def load_json(path: Path) -> dict:
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except Exception as exc:  # noqa: BLE001
        fail(f"cannot parse {path.relative_to(ROOT)}: {exc}")


def localized_value(entry: dict, language: str) -> str | None:
    localization = entry.get("localizations", {}).get(language, {})
    unit = localization.get("stringUnit", {})
    value = unit.get("value", "")
    return value if isinstance(value, str) and value.strip() else None


def decode_swift_literal(raw: str) -> str:
    # The checked literals contain only simple escapes (\n, \", \\).
    return raw.replace("\\n", "\n").replace('\\"', '"').replace("\\\\", "\\")


def main() -> int:
    catalog = load_json(CATALOG_PATH)
    if catalog.get("sourceLanguage") != "en":
        fail("Localizable.xcstrings sourceLanguage must be 'en'")
    strings = catalog.get("strings", {})
    if not strings:
        fail("Localizable.xcstrings has no keys")
    missing = []
    for key, entry in strings.items():
        for language in REQUIRED_LANGUAGES:
            if not localized_value(entry, language):
                missing.append(f"{key!r} [{language}]")
    if missing:
        fail("missing translations: " + ", ".join(missing[:10]))

    info_catalog = load_json(INFO_CATALOG_PATH)
    display = info_catalog.get("strings", {}).get("CFBundleDisplayName", {})
    for language in REQUIRED_LANGUAGES:
        if not localized_value(display, language):
            fail(f"InfoPlist.xcstrings CFBundleDisplayName missing [{language}]")

    if not INFO_PLIST_PATH.exists():
        fail("Info.plist is missing; run xcodegen generate")
    with INFO_PLIST_PATH.open("rb") as handle:
        plist = plistlib.load(handle)
    if plist.get("CFBundleDevelopmentRegion") != "en":
        fail("Info.plist CFBundleDevelopmentRegion must be en")
    localizations = set(plist.get("CFBundleLocalizations", []))
    if not {"en", "de", "zh-Hans"}.issubset(localizations):
        fail(f"Info.plist CFBundleLocalizations must include en, de, zh-Hans (got {sorted(localizations)})")

    known = set(strings)
    patterns = [
        re.compile(r'String\(localized:\s*"((?:[^"\\]|\\.)*)"'),
        re.compile(r'Text\("((?:[^"\\]|\\.)*)"'),
        re.compile(r'Button\("((?:[^"\\]|\\.)*)"'),
        re.compile(r'\.navigationTitle\("((?:[^"\\]|\\.)*)"'),
        re.compile(r'confirmationDialog\(\s*"((?:[^"\\]|\\.)*)"', re.S),
        re.compile(r'\.alert\("((?:[^"\\]|\\.)*)"'),
        re.compile(r'TextField\("((?:[^"\\]|\\.)*)"'),
        re.compile(r'Picker\(\s*"((?:[^"\\]|\\.)*)"', re.S),
        re.compile(r'\.accessibilityLabel\("((?:[^"\\]|\\.)*)"'),
        re.compile(r'\.accessibilityHint\("((?:[^"\\]|\\.)*)"'),
    ]
    unknown = set()
    for path in sorted(APP.rglob("*.swift")):
        text = path.read_text(encoding="utf-8")
        for pattern in patterns:
            for match in pattern.finditer(text):
                raw = match.group(1)
                if "\\(" in raw:  # Swift string interpolation: built dynamically
                    continue
                key = decode_swift_literal(raw)
                if key not in known:
                    unknown.add(f"{path.relative_to(ROOT)}: {key!r}")
    if unknown:
        fail("source keys missing from Localizable.xcstrings: " + "; ".join(sorted(unknown)[:10]))

    print(
        f"OK: localization catalog has {len(strings)} keys with en/de/zh-Hans; "
        "InfoPlist display name and source keys are in sync"
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
