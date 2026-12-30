# Localization

Tooth Brush Hero ships **English (source), German and Simplified Chinese (zh-Hans)**.

| Language | Code | App display name |
| --- | --- | --- |
| English | `en` | Tooth Brush Hero |
| German | `de` | Zahnputzheld |
| Simplified Chinese | `zh-Hans` | 刷牙小英雄 |

The language follows the iOS system/app language setting (per-app language is available in iOS
Settings). There is no in-app language picker.

## Files

- `ToothBrushHero/Resources/Localizable.xcstrings` — String Catalog with source language `en`
  and translations for `de` and `zh-Hans`. Keys are the English source strings (including format
  strings with `%@` / `%d` placeholders).
- `ToothBrushHero/Resources/InfoPlist.xcstrings` — localizes `CFBundleDisplayName`.
- `ToothBrushHero/Info.plist` / `project.yml` — `CFBundleDevelopmentRegion = en`,
  `CFBundleLocalizations = [en, de, zh-Hans]`, `developmentLanguage: en`.
- `ToothBrushHero/App/Strings.swift` — centralized bilingual lookup for copy that is used in
  strings, announcements and enum display data.
- `scripts/check_localization.py` — CI check for translation completeness and source-key sync.

## Adding or changing a string

1. Write the English copy. In SwiftUI use a literal (`Text("Great job!")`, `Button("Continue")`,
   `.navigationTitle(...)`, `.accessibilityLabel(...)`) — SwiftUI looks the literal up in the
   String Catalog. For strings built in Swift or with parameters use:
   ```swift
   String(localized: "Gate %d of %d")            // static / format key
   String(format: String(localized: "Gate %d of %d"), active, total)
   ```
   Keep parameter order consistent between the key and every translation.
2. Add the key to `ToothBrushHero/Resources/Localizable.xcstrings` with German and Chinese
   `stringUnit` values (Xcode: Editor → String Catalog; or edit the JSON).
   German should preserve the established UI wording where one exists; Chinese is Simplified.
3. Run:
   ```bash
   python3 scripts/check_localization.py
   ```
   The check fails when a key lacks de/zh-Hans, when a source literal has no catalog entry, or
   when the InfoPlist display name/localizations are incomplete.
4. Avoid hardcoding German-only properties (`germanName`, etc.); use language-neutral names such
   as `displayName` / `spokenName`. Enum raw IDs stay stable because persistence depends on them.

## Format & plural notes

- We do not use automatic plural rules in code. One/other variants are separate keys, e.g.
  `"1 coin"` / `"%d coins"` and `"1 day in a row"` / `"%d days in a row"`; add both when adding
  count-dependent copy.
- Use `%@` for strings and `%d` for integers. `%` signs in copy must be escaped as `%%`.
- New lines in keys (e.g. mouth-map labels) are `\n` in both the key and translations.

## VoiceOver and TTS

- VoiceOver announcements live in `Strings.voiceOver*` and are produced by `SessionOrchestrator`
  (injected in tests).
- Spoken TTS messages live in `Strings.speech*`; `SpeechCoach` picks a voice for the app's current
  language via `SpeechLanguage` (`de-DE`, `en-US`, `zh-CN`) by mapping the app's preferred
  localization (`Bundle.main.preferredLocalizations`), preferring premium/enhanced voices and the
  exact locale. Unknown languages fall back to English.
- The settings voice-availability hint uses `Strings.voiceUnavailableHint`.

## Testing

- Existing UI tests pin German via `-AppleLanguages (de)` and `-AppleLocale de_DE` so copy
  assertions remain stable. New tests that run other languages pass `language:` to `launchApp`.
- `ToothBrushHeroUITests.testEnglishAndChineseLocalization` is a smoke test for en and zh-Hans.
- `ToothBrushHeroTests/SpeechLanguageTests` covers TTS language mapping.
- `python3 scripts/check_localization.py` runs in `scripts/ci_static_checks.sh` (local pipeline and
  the GitHub Actions static job).

## Guidance copy pending review

The surface names, hints, spoken cues, onboarding pages and the parent re-brush note (#6) are
drafts written for this project. A dental professional should review the guidance and the German,
English and Chinese versions before a store release. Keys
to review: `Outside`, `Inside`, `Chewing surfaces`, `Small circles, gentle pressure.`,
`Little circles on the inside too – don't skip it!`, `Scrub gently back and forth.`,
`Outside first!`, `Now the inside!`, `Now the chewing surfaces!`, the onboarding texts
(`Ave, hero!`, `Brush each surface`, `For parents` and their bodies), and
`Grown-ups: check how brushing went and help clean any missed areas.`

For the twice-daily and caregiver guidance, see the [NHS advice on children's teeth](https://www.nhs.uk/live-well/healthy-teeth-and-gums/taking-care-of-childrens-teeth/)
and [German KAIplus guidance](https://www.kindergesundheit-info.de/themen/risiken-vorbeugen/alltagstipps/zahngesundheit/zaehneputzen-mit-kai/).
The app's current surface order differs from KAI and remains subject to dental review (#37).

## Screenshots

`docs/screenshots/` currently shows the German UI (taken before the surface guide and the intro; refresh them with the workflow below). English and Simplified Chinese sets can be
generated on demand without any temporary commits: run the **Screenshots** workflow in GitHub
Actions (choose `en` or `zh-Hans`) or `bash scripts/ci_screenshots.sh en` on a Mac, then copy the
images you want from the artifact / `build/screenshots/<language>/`. See
[development.md](development.md#regenerating-screenshots).
