# Testing strategy, timing and flake policy

How the automated tests are organised, what they cost, and the rules that keep them fast and
stable. The per-test inventory and the manual device checklist are in [test-plan.md](test-plan.md).

## Strategy

| Layer | What it proves | Runs on |
| --- | --- | --- |
| `BrushCore` unit tests (134) | Schedule, rewards, persistence, parent gate. Floor: **90 %** lines | Linux CI container, any Mac |
| App unit tests (87) | `AppModel`, `SessionOrchestrator`, audio policy, `SpeechLanguage`, `LaunchOptions`, `MotionPolicy` with fakes | iOS Simulator |
| UI tests (11) | End-to-end flows through the real app | iOS Simulator |
| Manual device checklist | Haptics, audio, signing, real hardware ([test-plan.md](test-plan.md) §6) | iPhone |

Push logic into pure, injectable types and test it in the unit layers. UI tests cover only what
needs the real view hierarchy. App logic coverage (`scripts/ci_coverage_ios.sh`) must stay at
**≥ 90 %** over `AppModel`, `SessionOrchestrator`, `AudioInterruptionPolicy`, `SpeechLanguage`,
`LaunchOptions` and `MotionPolicy` (measured 97.7 %; views and AVFoundation/UIKit wrappers are
excluded).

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
   received" in `testParentGateOpensSettingsAndModePersists`. `AppModel.refreshVoiceAvailability()`
   now does the lookup off the main thread (started at launch and when Settings opens) and
   publishes the result.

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
