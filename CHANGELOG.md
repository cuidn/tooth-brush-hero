# Changelog

All notable changes are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/); versions follow the pre-1.0 rules in
[docs/development.md](docs/development.md#releases-and-versioning).

## [Unreleased]

### Added
- Mosaic workshop puzzle mode (#43–#47): rebuild the Arena picture from a shuffled 4×4 / 6×6 / 8×8
  tile grid with tap-to-select/tap-to-place, saved progress, parent-selectable grid size, and
  VoiceOver/localized copy.
- Puzzle mode: "Restart puzzle" (with confirmation once tiles are placed) so a stuck puzzle can be
  abandoned and a grid size changed in Settings takes effect.
- Puzzle mode picture choice (#48): besides the Arena, the puzzle can use the Legionary helmet
  (`PuzzleHelmet`, a dedicated 960 px picture in the arena's Roman palette: a centurion helmet with a
  red crescent crest, brass band and cheek plates on a glowing disc in a laurel wreath, with fine
  detail so the tiles are easy to tell apart). The start card lets the child pick
  the picture; "Change picture" is available on an unfinished puzzle at once (it asks first once
  tiles are placed) and keeps the last picture selected. Cut tiles are freed on a memory warning.
- Puzzle mode: tap the reference picture to open a full-screen viewer with pinch-to-zoom (up to 5×),
  drag, double-tap and − / + buttons (`ZoomPan` in `BrushCore`), so the picture's details are easy to
  compare with the tiles. English, German and Chinese copy.
- Brushing guidance (#6): areas are split into outside → inside → chewing surfaces, with two steps for front areas, plus a surface indicator, hint, spoken cue, haptic and VoiceOver announcement; a three-page first-run introduction (replayable from the parent settings); an optional re-brush reminder for parents. English, German and Chinese copy is a draft pending dental review.
- Opt-in screenshot workflow, test/coverage job summary, issue and PR templates, security policy.
- AI agent instructions (`AGENTS.md`, `CLAUDE.md`, `.github/copilot-instructions.md`) and a static
  check for required docs/agent files.

### Changed
- Clarify brushing-surface and caregiver guidance and remove unsupported duration comparisons (#37).
- Leave room between Milo's helmet and the greeting on the home screen.
- The brushing mosaic (#39) is now one recognizable Roman picture per gate (laurel wreath, helmet,
  eagle, shield, amphora, Colosseum) instead of slices of one wide image. The active piece uncovers
  tile by tile as its gate is brushed; upcoming pieces show their gate number, completed ones a
  check seal. Completed, active and upcoming differ by shape and glyph, not only by color; the
  completion flourish respects Reduce Motion; VoiceOver names the active piece and its progress.
  On short screens the timer ring scales down so the mosaic stays visible.
- Brushing guidance now pairs the active area and surface and announces the action first.
- The Home brushing summary reflects the actual schedule duration and area count.
- Documentation restructured: index (`docs/README.md`), `docs/testing.md` (merged the former test plan), ADRs, `ROADMAP.md`, extended docs checks.
- App, unit-test and UI-test targets build in Swift 6 language mode with complete strict concurrency.
- Version bumps are scripted and the version is checked for consistency (`scripts/bump_version.sh`,
  `scripts/check_build_config.py`).
- Faster, more reliable UI tests (fast mode); stricter lint, warning and analysis gates in CI.
- Split the monolithic `AppModel` into focused `@Observable` stores (`RewardsStore`,
  `SettingsStore`, `WorkshopStore`, `WardrobeStore`, `SessionRecoveryStore`) with a
  `ProgressRepository` persistence layer, `AppDateContext`, and a thin composition root; views now
  update only for the observable state they read (#8).
- CI runs the macOS job in two tiers: pushes to `main` run the unit tests and a three-test UI smoke
  list; pull requests, a nightly run and manual dispatches run the full suite, device build, analysis
  and Release checks (`ZP_TEST_TIER`, `scripts/ui_smoke_tests.txt`). In the full tier the device
  build, analysis and Release checks run in a second macOS job (`ios-static-builds`) in parallel with
  the simulator tests. A failed nightly run opens (or updates) a `nightly-failure` issue.
- The macOS CI jobs pin the Xcode version (`.xcode-version`, `scripts/ci_select_xcode.sh`) instead of
  relying on the runner image default.

### Fixed
- Restored brushing sessions resume music and VoiceOver announces the current surface.
- Resetting progress also removes any saved recovery copies.
- Badge and wardrobe unlock text now derives from the same thresholds as unlock logic.
- Voice availability is looked up off the main thread (first lookup could block for tens of seconds).

## [0.1.0]

- Initial version.
