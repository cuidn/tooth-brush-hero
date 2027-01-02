# Testing

How the tests are organised, what they cover, what they cost, and the rules that keep them fast and
stable: strategy and layers, the UI-test fast mode, timings and the flake policy, the test inventory
and the manual device checklist.

- [Strategy](#strategy) · [CI test tiers](#ci-test-tiers) · [Timing](#timing) ·
  [Test inventory](#test-inventory) · [Manual device checklist](#manual-device-checklist-iphone-12-pro-max)

## Strategy

| Layer | What it proves | Runs on |
| --- | --- | --- |
| `BrushCore` unit tests (194) | Schedule, rewards, persistence, parent gate, puzzle model. Floor: **90 %** lines | Linux CI container, any Mac |
| App unit tests (154) | `AppModel` composition root, observable stores, persistence/date context, `SessionOrchestrator`, audio policy, `SpeechLanguage`, `LaunchOptions`, `MotionPolicy` with fakes | iOS Simulator |
| UI tests (26; 24 regular + 2 opt-in screenshots) | End-to-end flows through the real app | iOS Simulator |
| Manual device checklist | Haptics, audio, signing, real hardware ([checklist below](#manual-device-checklist-iphone-12-pro-max)) | iPhone |

Push logic into pure, injectable types and test it in the unit layers. UI tests cover only what
needs the real view hierarchy. App logic coverage (`scripts/ci_coverage_ios.sh`) must stay at
**≥ 90 %** over `AppModel`, `ProgressRepository`, `AppDateContext`, `RewardsStore`,
`SettingsStore`, `WorkshopStore`, `WardrobeStore`, `SessionRecoveryStore`,
`SessionOrchestrator`, `AudioInterruptionPolicy`, `SpeechLanguage`, `LaunchOptions` and
`MotionPolicy` (views and AVFoundation/UIKit wrappers are excluded).

## CI test tiers

`scripts/ci_ios_test.sh` takes `ZP_TEST_TIER` (`full` by default, so local runs are unchanged):

| Tier | Runs | Used by |
| --- | --- | --- |
| `full` | all app unit tests and every UI test | pull requests, nightly, manual dispatch, local default |
| `fast` | all app unit tests and the UI tests listed in [`scripts/ui_smoke_tests.txt`](../scripts/ui_smoke_tests.txt) | every push to `main` |

The smoke list covers five flows whose breakage would make the app unusable: a complete
session with its reward, the parent gate into settings, and the first-run introduction. Everything
else is exercised by the unit tests and by the `full` tier. `scripts/check_ui_smoke_tests.py` (part
of the static checks) fails when a listed test is renamed or removed, so the list cannot silently
shrink. To add a flow to the fast tier, append `Class/testName` to the list; keep the whole list
under about 90 s.

Measured fast-tier numbers are in [Timing](#timing).

## UI test fast mode (`ZP_UI_TEST_FAST=1`)

Debug builds only (parsed in `LaunchOptions.swift` inside `#if DEBUG`, compiled out of Release and
checked by `scripts/ci_release_checks.sh`). It

- forces **Reduce Motion** on (`MotionPolicy`): mascot, confetti and spring animations are
  skipped, so XCTest no longer waits for the app to go idle;
- shortens the celebration delay before "Continue" from 3 s to 0.25 s.

`UITestCase.launchApp` enables it by default. `testNormalAnimationsSmoke` launches **without** it,
so real animations and the full 3 s delay stay covered. Reduce Motion behaviour is covered by
`MotionPolicyTests` (resolution of system vs forced setting, ring timeline pausing) and by the
manual checklist.

`LiveProgressRing` honours Reduce Motion: its 30 fps `TimelineView` is paused and the ring is a
snapshot redrawn once per displayed second. That is the accessibility behaviour users get with the
system setting, not only a test shortcut.

## Timing

Measured locally on an Apple-silicon Mac, iOS 27.3 Simulator, `scripts/ci_ios_test.sh` (coverage
on), 2026-12-29. "Before" is `main` at `3335151`.

| Test | Before | After |
| --- | --- | --- |
| `testCompleteSessionAwardsCoinStreakAndSticker` | 50.6 s | 23.3 s |
| `testThirdSessionIsCappedAndExplained` | 32.4 s | 16.0 s |
| `testParentGateOpensSettingsAndModePersists` | 35.6 s | 24.9 s |
| `testBackgroundingPausesSession` | 13.4 s | 9.6 s |
| `testRelaunchOffersResumeAndContinuesSession` | 22.7 s | 15.5 s |
| `testPauseThenQuitReturnsHomeWithoutReward` | 18.1 s | 9.5 s |
| `testWardrobeSelectionPersists` | 21.0 s | 13.8 s |
| `testParentGateLocksAfterThreeWrongAnswers` | 19.5 s | 15.0 s |
| `testEnglishAndChineseLocalization` | 21.5 s | 14.6 s |
| `testAccessibilityTextSizeKeepsControlsReachable` | 14.2 s | 9.1 s |
| `testNormalAnimationsSmoke` (new) | - | 14.4 s |
| **UI wall time** | **249.1 s** (10 tests) | **165.7 s** (11 tests; 151 s without the new smoke test) |
| Whole `ci_ios_test.sh` (build + unit + UI) | 343 s | 232 s |

On GitHub (macos-15, Xcode 16.4, run 52546537375 on `main`):

| | Before | After |
| --- | --- | --- |
| UI tests (wall time) | 272.6 s (10 tests, from the ticket) | **176.9 s** (11 tests; about 162 s without the new smoke test) |
| "Build and test on iOS Simulator" step | 599 s | 524 s |
| Whole `ios-tests` job (drift, device build, analyze, tests, coverage, release checks) | 786 s | **661 s** |

**Targets: UI wall time <= 150 s and iOS job <= 7 min.** The UI suite is 27 s over on GitHub (and
within 1 s locally without the smoke test) and the job is about 4 min over. Measured blockers:

- About 16 app launches of roughly 6 s each, plus typing and navigation, make up most of the
  remaining UI time; XCUITest cannot shorten that, and parallel testing did not help (below).
- About 347 s of the 524 s simulator step is *not* UI tests: compiling the app and test bundles
  with coverage on a 3-core runner, booting the simulator and the unit tests. Only caching
  (DerivedData / SwiftPM) or a faster runner can reduce that, which is the CI pipeline ticket
  (#12).

### Where the time went

1. **`waitForExistence(timeout:)` is slow.** Its first check happens about **one second after the
   call** even when the element is already on screen, and it then polls once per second. The suite
   made ~70 such calls, so roughly a minute was dead time. UI tests now use
   `element.appears(timeout:)` (checks immediately, then every 0.1 s) and an equivalent
   `waitForLabel`. This was the largest single saving.
2. **Animation idle waits.** XCTest waits for the app to go idle after every tap. Fast mode removes
   the animations that kept it busy.
3. **Fixed delays.** The 3 s celebration delay (0.25 s in fast mode) and fixed `Thread.sleep`
   calls in the background and relaunch tests (replaced by conditions, see below).
4. **A main-thread stall in the app.** The first `AVSpeechSynthesisVoice.speechVoices()` call
   measured **38 s** on a cold simulator (35 ms warm, with 8 s spikes). `SettingsView` read it on
   the main thread, which showed up as an intermittent 60 s "app event loop idle notification not
   received" in `testParentGateOpensSettingsAndModePersists`. `SettingsStore.refreshVoiceAvailability()`
   now does the lookup off the main thread (started at launch and when Settings opens) and
   publishes the result.

### Fast vs full tier on GitHub

First measurement of the [CI test tiers](#ci-test-tiers) on `macos-15` (3 cores, Xcode 16.4,
2026-12-30; **one run each**, and runner variance is 2-5x per phase, so read these as indicative,
not as averages):

| | `fast` (push to `main`, run 52631294913) | `full` (dispatch, run 52633046310) |
| --- | ---: | ---: |
| Whole workflow run | **501 s** | 978 s |
| `ios-tests` job | 474 s | 952 s |
| Simulator boot / build-for-testing / tests | 89 / 200 / 105 s | 109 / 222 / 360 s |
| UI tests | 3 tests, 63 s | 16 tests (1 skipped), 280 s |
| Device-SDK build / analyze / Release checks | skipped | 88 / 35 / 95 s |

After the device build, analyze and Release checks moved into their own parallel job
(`ios-static-builds`, run 52641411091, `full` tier): whole run **602 s** (`ios-tests` 582 s,
`ios-static-builds` 113 s, the latter finishing about 8 minutes before the former). Part of the drop
from 978 s is a faster runner in that run (boot 75 s, build 183 s, UI tests 206 s against 109, 222
and 280 s before), so the split itself is worth about 100-220 s, the time those checks used to add
to the critical path. Individual UI tests take 8-21 s each (about 10 s of it is app launch); the
slowest test of the earlier run, `testOnboardingAndGuidanceAreLocalized`, took 54 s there and 19 s
here with identical code, which is runner noise, not test cost.

What the fast tier does not remove: about 300 s of simulator boot and compile with coverage, which
is the floor on this runner. The UI suite grew from 11 to 16 tests and is now about 30 % of the full
job (it was about 18 % of the 15-minute run measured before the tiers). Re-measure after a few more
runs before changing the smoke list or the runner; see the [experiments below](#ci-runtime-experiments-12-what-did-not-help).

### CI runtime experiments (#12): what did not help

`ci_ios_test.sh` records `simulator-boot`, `build-for-testing` and `tests` phase times and the
job summary shows them next to the test counts, so every run documents itself. Two ideas were
measured on GitHub's `macos-15` runner (3 cores) and **not kept**:

| Run | Variant | boot | build | tests | `ios-tests` job |
| --- | --- | ---: | ---: | ---: | ---: |
| 1 | DerivedData cache, miss | 94 s | 251 s | 266 s | 870 s |
| 2 | DerivedData cache, exact hit | 109 s | 183 s | 300 s | 894 s |
| 3 | boot started early, blocking | hidden | 44 s | 195 s | 558 s |
| 4 | boot started early, blocking | 73 s step | 63 s | 257 s | 904 s |
| 5 | boot started early, in background | hidden | 53 s | 304 s | 915 s |

- **DerivedData cache** (restored with file mtimes reset to commit times): even with identical
  sources it only cut the build phase from 251 s to 183 s, and the job total was unchanged
  (870 s vs 894 s). Not worth a 10 GB cache and the extra moving parts.
- **Overlapping the simulator boot** with the device build/analyze/compile: the boot disappears
  from its own phase, but the device build then took 238-316 s instead of 53-108 s because the
  booting simulator competes for the 3 cores. The work shifts between steps and the total stays
  about the same.
- **Runner variance dominates.** The same workload ran 558 s once and 870-915 s four times;
  single phases vary by 2-5x. Compare several runs, never one, before attributing a change to a
  cause. Reducing the amount of work (fast mode, fewer waits, #20) is the reliable lever; a larger
  runner is the other.

### Parallel testing: evaluated, not enabled

Xcode runs test **classes** in parallel, so the UI tests were split into `SessionFlowUITests`
(6 tests, about 94 s of work) and `HomeAndSettingsUITests` (5 tests, about 88 s) on a shared
`UITestCase` base. With `-parallel-testing-enabled YES -parallel-testing-worker-count 2`, two runs
passed (2/2 stable, both clones used) but were **not faster**: Xcode's elapsed time was 262 s and
261 s against 247 s for the same serial suite, because cloning and booting a second simulator and
CPU contention cost more than the overlap saves. A 3-core GitHub runner has less headroom than
this Mac, so `ci_ios_test.sh` stays serial. Revisit with a larger runner or a lighter app launch;
the class split keeps that a one-flag change.

## Flake policy

- **Wait on conditions, never on time.** Use `element.appears(timeout:)`, `waitForHittable`,
  `waitForLabel` and `app.wait(for:)`. No fixed `Thread.sleep` in tests (the 0.1 s polling inside
  the helpers is the only allowed sleep). Before adding a sleep, find the signal that proves the
  state you need: for example, the pause overlay proves the background handler has saved the
  session, and a changed countdown proves `elapsed > 0`.
- **Generous timeouts are free.** A timeout only costs time when the condition fails. Use 15 s for
  screen transitions rather than 5 s (a 5 s wait for the pause button flaked once on CI).
- **No retries to hide failures.** A flaky test gets a root-cause fix or is quarantined with an
  issue; the CI job is never simply re-run until green.
- **Investigate stalls, not only failures.** A test that passes but takes minutes (see item 4
  above) is a bug report. Look at the xcresult activity timeline:
  `xcrun xcresulttool get test-results activities --path build/TestResults.xcresult --test-id <id>`.
- **Isolation:** every test launches with `ZP_UI_TEST_RESET=1` (except relaunch steps that must
  keep state) and pins the language, so tests do not depend on order or on simulator state.

## Test inventory

### Layers and commands

| Layer | Location | Environment | Command |
| --- | --- | --- | --- |
| Core unit tests | `BrushCore/Tests/BrushCoreTests` | Linux (Swift 6.2) / GitHub Actions | `swift test --package-path BrushCore` |
| App unit tests | `ToothBrushHeroTests` | iOS Simulator / CI macOS | `bash scripts/ci_ios_test.sh` |
| UI smoke tests | `ToothBrushHeroUITests` | iOS Simulator / CI macOS | `bash scripts/ci_ios_test.sh` |
| Static & localization checks | `scripts/ci_static_checks.sh`, `scripts/check_localization.py` | Linux/macOS | `bash scripts/ci_static_checks.sh` |
| Local pipeline | `scripts/ci_local.sh` | Linux + optional Mac over SSH | see below |
| Manual device checks | §6 | iPhone 12 Pro Max + Xcode | Xcode Run |

### Core tests (`BrushCore`, 194 tests)

Coverage groups:

- **Schedule/session**: zone boundaries, pause/resume, background drift, clamping, monotonic clock
  with forward/backward wall-clock and DST jumps, 2-minute mode, accelerated test schedule,
  restoring a session paused at elapsed time, restore validation, restored finish only once.
- **Rewards**: coins/badges/streaks, month/year/local-calendar boundaries, clock-back handling,
  daily 2-session reward cap (third+ gives 0 coins and no state change; midnight reset; past-day
  handling) and v1.9 morning/evening slots (14:00 boundary, slot fills, legacy migration,
  streak stays "one rewarded session per day").
- **Weekly truce**: single missed day forgiven, no stacking, unrecoverable gap does not consume,
  new week restores availability, DST/month/year boundaries, `activeStreak` visibility, Monday
  week start.
- **Persistence**: throwing store, corrupt backup (latest only), version handling, tolerant decoders
  for all models, lossy/clamped workshop with 40-sticker cap, legacy fixtures, round trips.
- **Parent gate**: question range/determinism, guard lockout (30/60/300 s), escalation, reset,
  persistence with progress, legacy save fallback.
- **Mosaic (#39)**: motif sequences for 1/4/6/8 gates, reveal counts at the edges, monotonic and
  non-finite progress, deterministic scatter order; `BattleProgress.activeGateProgress`.
- **Tile puzzle (#43, #48)**: shuffled permutation/determinism, correct vs wrong/occupied
  placement, completion detection, `placedCount`, completion date, Codable round-trip,
  corrupt/legacy save handling, and picture defaults (Arena vs Legionary helmet, legacy/unknown
  image fallback).
- **Zoom/pan (`ZoomPan`)**: scale clamped to 1×–5×, offset clamped to the zoomed picture's edges,
  double-tap toggle, reset, and non-finite/non-positive input ignored.
- **Other models**: `BattleProgress`, `WorkshopState`, `MiloOutfit`, `AppSettings`,
  `ActiveSessionRecord`, `DayKey`.
- Coverage floor: **90 % lines** (`bash scripts/ci_coverage_core.sh`); current run is recorded in
  CI job summary.

### App unit tests (`ToothBrushHeroTests`, 154 tests)

Using fakes (`TestDoubles.swift`: clock, store, speech, audio, haptics, audio session/events,
announcement and active-session recorders):

- `AppModelTests` (40): composition/wiring, dependency injection/settings, voice/audio forwarding,
  ducking, voice availability, completion/persistence, save/load warnings, workshop/wardrobe
  mutations, reset, clock-derived streak/today state, midnight/timezone notifications,
  parent-gate persistence and lockout across relaunch, active-session lifecycle/expiry, morning/
  evening slots, daily cap and weekly truce through the model.
- `ProgressRepositoryTests` (8): load/save warnings, reset, Debug launch hooks (including the
  puzzle-last-tile seed), stale/fresh active session load behavior, and that `persist()` writes
  every `AppProgress` slice.
- `AppDateContextTests` (3): pinned calendar, revision refresh, and calendar-day notifications.
- `RewardsStoreTests` (6): completion/persist-once, capped sessions, day-derived values after a
  date refresh, 14-day history and badge order.
- `SettingsStoreTests` (8): initial service wiring and ducking, per-setting forwarding and no-op
  saves, mode clears the pending session, puzzle grid size, onboarding, parent-gate escalation,
  async voice lookup and reset-service synchronization.
- `WorkshopStoreTests` (8): free-sticker persistence, puzzle start/place/reject/complete/reset,
  restarting an in-progress puzzle with a new grid size, helmet-picture persistence, injected
  completion clock and legacy saves without a puzzle; `WardrobeStoreTests` (4):
  locked-item rejection, persisted selection, sanitised outfit; `PuzzleTileCacheTests` (10): one tile
  per piece, gap-free cuts for non-divisible sizes, tile content per cell, per-grid caching and
  shared caches for both pictures, the 960 px helmet asset, purge and the memory-warning purge; `SessionRecoveryStoreTests` (2):
  restore-window expiry and no-save clears.
- `ObservationIsolationTests` (3): with `withObservationTracking`, workshop reads are unaffected by
  reward/settings writes, reward reads are unaffected by workshop/voice writes, and a mode read is
  unaffected by voice changes.
- `SessionOrchestratorTests` (32): start/idempotence, monotonic timing, zone announcements and
  banners, pause/resume/background audio, stop/quit, finish once, coin delay, active-session
  persistence, restored sessions, publish-only-on-visible-change, VoiceOver announcements.
- `AudioInterruptionPolicyTests` (5) and `AudioCoordinatorTests` (9): interruption decisions,
  session activation/deactivation, retries, effects/music toggles, route loss.
- `ContrastTests` (6): WCAG AA checks for text/alert/background contrast tokens.
- `SpeechLanguageTests` (2): preferred localization → TTS language mapping and identifiers.
- `MotionPolicyTests` (5): Reduce Motion resolution (system or UI-test fast mode) and when the
  progress ring's 30 fps timeline is paused (#20).
- `LaunchOptionsTests` (3): `ZP_UI_TEST_*` parsing, including `ZP_UI_TEST_FAST`,
  `ZP_UI_TEST_SKIP_ONBOARDING` and `ZP_UI_TEST_SEED_PUZZLE_LAST` (Debug only).
- Also in `AppModelTests`/`SessionOrchestratorTests` (#6): onboarding completion/replay/skip flag,
  re-brush reminder setting, and surface cues (outside first, one cue per step, none while paused,
  resume mentions the current surface, a new area announces its own first surface).

### UI tests (`ToothBrushHeroUITests`, 26 tests: 24 regular + 2 opt-in screenshots)

Split across `SessionFlowUITests` (session lifecycle, 7 tests), `HomeAndSettingsUITests`
(5 tests), `GuidanceUITests` (6 tests: onboarding walk-through shown once, accessibility-size
onboarding, skip/replay and the re-brush reminder, surface guide moving on, en/zh onboarding
smoke), `PuzzleUITests` (6 tests: complete a seeded puzzle and verify persistence; restart an
unfinished puzzle; start a Legionary-helmet puzzle; change the picture with and without placed tiles; open the zoomable reference picture) and
`ScreenshotUITests` (2 opt-in screenshot tests skipped unless `ZP_SCREENSHOT_RUN=1`), on a shared
`UITestCase` base.
The base launches with `ZP_UI_TEST_SKIP_ONBOARDING=1` unless a test is about the intro. Strategy, timings and the flake policy are
in the sections above.

All tests pin German via `-AppleLanguages (de)` and `-AppleLocale de_DE` where they assert German
copy, except the localization smoke test.

- `testCompleteSessionAwardsCoinStreakAndSticker`: home → accelerated session → celebration
  (coins/streak/badge) → continue → home values; rewards album; workshop place/persist.
- `testWardrobeSelectionPersists`: default outfit, locked item disabled, select "No headgear",
  persist across relaunch.
- `testBackgroundingPausesSession`: Home button pauses, resume overlay, continue.
- `testParentGateOpensSettingsAndModePersists`: gate unlock, settings, 2-minute mode + toggles,
  relaunch persistence.
- `testParentGateLocksAfterThreeWrongAnswers`: lockout message/countdown, disabled input/submit,
  same question during lockout.
- `testPauseThenQuitReturnsHomeWithoutReward`: quit confirmation, no reward.
- `testRelaunchOffersResumeAndContinuesSession`: background save → terminate → relaunch →
  "Resume brushing?" → paused overlay → continue.
- `testAccessibilityTextSizeKeepsControlsReachable`: accessibility Dynamic Type launch, Home and
  parent gate controls reachable.
- `testThirdSessionIsCappedAndExplained`: 3 short sessions; third shows the capped explanation and
  no coin, Home shows 2 coins / 2 sessions today; slot elements exist.
- `testEnglishAndChineseLocalization`: launch in English and Simplified Chinese; start button,
  parents button and today status show localized copy.
- `testMosaicNamesTheActivePieceAndMovesOnPerGate`: the mosaic reports 0 of 6 pieces with the
  laurel wreath active, then 1 of 6 with the helmet active after the first gate (#39).
- `testNormalAnimationsSmoke`: the only test without fast mode; real animations and the full 3 s
  celebration delay still lead from a finished session back to Home.
- `testCompletePuzzleWithLastTile` (`PuzzleUITests`): launches a seeded 4×4 puzzle with one tile
  left, switches to Puzzle mode, selects the tile and its slot, checks the completion card and
  relaunches to verify the completed state persists (#47).
- `testRestartInProgressPuzzleShufflesAllTilesBackToTheTray` (`PuzzleUITests`): restarts the seeded
  unfinished puzzle through the confirmation and checks every tile is back in the tray.
- `testStartPuzzleWithLegionaryHelmetPicture` (`PuzzleUITests`): chooses the Legionary helmet on
  the start card, starts the puzzle and checks the helmet reference picture and tiles (#48).
- `testChangePictureIsAvailableBeforeAnyTileIsPlaced` and `testChangePictureAsksBeforeDiscardingPlacedTiles`
  (`PuzzleUITests`): "Change picture" works at once on an empty board, keeps the last picture
  selected, and asks first when tiles are placed.
- `testReferencePictureOpensZoomableViewer` (`PuzzleUITests`): opens the reference picture full
  screen, checks 100 % with zoom-out disabled, zoom-in to 150 %, double-tap back to 100 %, and Close.

UI tests use the `ZP_UI_TEST_*` environment shortcuts (Debug builds only; compiled out of Release
and checked by `scripts/ci_release_checks.sh`). `ZP_UI_TEST_FAST=1` forces Reduce Motion and
shortens the celebration delay to 0.25 s.

### Static, localization and CI gates

- `scripts/ci_static_checks.sh`:
  - `swiftc -parse` for app/test/UI Swift files (skipped if `swiftc` is unavailable, e.g. the plain
    Linux static CI job; the iOS job compiles them),
  - shell syntax (`bash -n scripts/*.sh`),
  - XcodeGen drift by regenerating in a temp tree (skipped if `xcodegen` is unavailable),
  - `PrivacyInfo.xcprivacy` fields (no tracking/collected data, UserDefaults CA92.1),
  - `ZP_UI_TEST_` only in `LaunchOptions.swift` inside `#if DEBUG`,
  - release-check references and the localization catalog.
- `scripts/check_localization.py`: every key in `Localizable.xcstrings` has non-empty de and
  zh-Hans values; InfoPlist display name localizations exist; Info.plist declares en/de/zh-Hans;
  literal source keys used in Swift/SwiftUI exist in the catalog.
- GitHub Actions: `core-tests` (Swift container + coverage), `static-checks` (static/localization),
  `ios-tests` (build, 154 unit tests, 26 UI tests, app coverage ≥ 90 % for the selected app logic
  files) and `ios-static-builds` (device-SDK build, analyze, Release hooks/privacy checks; full
  tier, in parallel).
- Local pipeline: `bash scripts/ci_local.sh` (core + static), optional `--core-remote HOST`
  (pinned Swift container) and `--mac-host HOST` for the iOS stages; report in
  `build/local-ci/latest/summary.md`.

## Manual device checklist (iPhone 12 Pro Max)

CI cannot replace a signed install on physical hardware. The device checks in the CI `ios-static-builds` job prove that
`DEVELOPMENT_TEAM` resolves from the gitignored `Config/Local.xcconfig` and that the app compiles
for the device SDK; the steps below are the owner acceptance pass on the iPhone.

#### Build and install

- [ ] `bash scripts/setup_local_signing.sh <TEAM_ID>` (or an existing local `Config/Local.xcconfig`)
      is used; no Team ID or certificate is committed.
- [ ] Xcode signs a Debug build for the iPhone 12 Pro Max; the app installs and launches.
- [ ] `bash scripts/ci_device_checks.sh` passes locally (or the CI `ios-static-builds` job is green);
      the placeholder Team ID does not leak into tracked files.
- [ ] Setup, Developer Mode, trust and troubleshooting steps in
      [development guide](development.md) match the actual device experience.

#### Core flows

- [ ] First launch: Home layout complete; English, German and Simplified Chinese all render
      without truncation (switch the app language in iOS Settings or set `-AppleLanguages`).
- [ ] Start a 3-minute session: title, gate progress, banner, spoken start, ring smoothness.
- [ ] Zone changes: banner, horn, haptic, spoken announcement; last zone uses "Final round".
- [ ] Complete: celebration, triumph horn, coins/streak/badge; "Continue" returns Home with updated
      values.
- [ ] Normal animations (no Reduce Motion): mascot bobbing, ring animation and confetti play; the
      "Continue" button appears after about 3 s on the celebration screen.
- [ ] Reduce Motion on (iOS Settings → Accessibility → Motion): no mascot bobbing/confetti, the
      ring advances once per second and "Continue" still appears.
- [ ] Pause/stop: overlay, quit confirmation shows already-brushed progress; no reward on quit.
- [ ] Background/lock screen pauses; returning shows pause overlay; `.inactive` does not pause.
- [ ] Session recovery: brush ~1 min → Home → swipe app away → relaunch within 2 h →
      "Resume brushing?" → paused overlay → continue from the same progress; completion awards once.
      Let > 2 h pass (or change date) → offer disappears.
- [ ] Daily cap: 3rd session of the same local day is capped and explained; coins/counters do not
      change; next local day is normal.
- [ ] Morning/evening: before/after 14:00 marks the correct slot, greeting updates, rewards strip
      shows two dots per day.
- [ ] Weekly truce: one missed day is forgiven; a second single-day miss in the same week resets
      the streak with "New campaign! Your record: …"; no freeze consumed by a 2+ day gap.
- [ ] Parent gate: wrong answers lock 30/60/300 s, countdown/disabled input, same question;
      relaunch stays locked; correct answer unlocks.
- [ ] Mosaic workshop puzzle: switch Free/Puzzle; choose the Arena or Legionary helmet picture and
      start a puzzle (4×4/6×6/8×8); select a tile and
      place it; wrong slots are rejected; progress survives a relaunch; completing shows the
      completion card and the puzzle persists; "Restart puzzle" and "Change picture" ask first once tiles are placed (Change picture is always on screen), shuffles
      everything back and applies a grid size changed in Settings; on an iPhone 12 Pro Max the 8×8
      board and tray stay smooth while placing tiles; VoiceOver reads board, slots, tiles and completion.
- [ ] Puzzle reference picture: tap it to open the full-screen viewer; pinch to zoom (up to 5×), drag
      to pan without leaving the picture, double-tap to zoom in/out, use the − / + buttons and Close.
- [ ] Settings toggles and reset persist after relaunch; storage warning appears for a corrupted
      save (verify backup key in UserDefaults).
- [ ] Privacy card and `docs/privacy.md` match the data actually stored.

#### Audio & voice

- [ ] Call/Siri interruption: march pauses; after interruption with shouldResume it continues;
      voice announcements still work.
- [ ] AirPods disconnect: march pauses and does not blast through the speaker.
- [ ] Background music from another app is ducked during a session and released after leaving or
      backgrounding the app.
- [ ] Missing voice hint appears when no voice for the app language is installed.

#### Accessibility & localization

- [ ] Dynamic Type AX sizes: Home/Settings/Rewards/Parent gate scroll and remain usable; timer and
      celebration HUDs are capped at xxxLarge and do not clip.
- [ ] VoiceOver: timer ring is one element with remaining time/zone/gate value; start, zone,
      pause, resume, finish announcements; sticker actions (move/remove) and 44 pt remove target.
- [ ] Reduce Motion: Milo does not bob, no confetti, no spring/position animations.
- [ ] English, German and Chinese: key screens, spoken announcements and app display name.
- [ ] Contrast: secondary text, alert copy and icons are readable on light cards.
- [ ] Accessibility Inspector pass (manual, Mac).

#### Manual/CI notes

- Instruments before/after numbers (SwiftUI/Time Profiler/Energy) are a manual step; the repository
  includes publish-only-on-visible-change tests and a finite confetti burst.
- Xcode Organizer archive + Generate Privacy Report (manual on Mac).
