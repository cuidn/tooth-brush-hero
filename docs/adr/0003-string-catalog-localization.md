# 0003: Localization uses String Catalogs with English keys

Status: Accepted

## Context

The app ships in English, German and Simplified Chinese and started life as a German-only project.
Strings appear in SwiftUI views, in spoken announcements and in enum display data. Translations
must not silently go missing, and the German copy must stay unchanged during the move.

## Decision

- `Localizable.xcstrings` is the single catalog (source language `en`); `InfoPlist.xcstrings`
  localizes the display name. Keys are the English source strings.
- SwiftUI literals are looked up automatically; copy built in Swift goes through `Strings.swift`.
- `scripts/check_localization.py` fails CI if any key lacks a German or Chinese value, if the
  catalog and the literals used in source are out of sync, or if the Info.plist localizations drift.
- `STRING_CATALOG_GENERATE_SYMBOLS` is `NO`: natural-language keys do not produce valid Swift
  symbols and newer Xcode versions treat that as a build error.
- No in-app language picker; the app follows the system/per-app language, and TTS follows it too.

## Consequences

- Adding a string means editing one catalog and running the check; translators work in Xcode's
  catalog editor.
- English keys can change meaning when copy is edited, so key edits go through the documented
  workflow in [localization.md](../localization.md).
- UI tests that assert copy pin the language explicitly.
