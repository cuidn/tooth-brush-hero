# Test plan

## 1. Test layers

| Layer | Location | Environment | Command |
| --- | --- | --- | --- |
| Core unit tests | `BrushCore/Tests/BrushCoreTests` | Linux (Swift 6.2) / GitHub Actions | `swift test --package-path BrushCore` |
| App unit tests | `ToothBrushHeroTests` | iOS Simulator / CI macOS | `bash scripts/ci_ios_test.sh` |
| UI smoke tests | `ToothBrushHeroUITests` | iOS Simulator / CI macOS | `bash scripts/ci_ios_test.sh` |
| Static & localization checks | `scripts/ci_static_checks.sh`, `scripts/check_localization.py` | Linux/macOS | `bash scripts/ci_static_checks.sh` |
| Local pipeline | `scripts/ci_local.sh` | Linux + optional Mac over SSH | see below |
| Manual device checks | §6 | iPhone 12 Pro Max + Xcode | Xcode Run |

## 2. Core tests (`BrushCore`, 134 tests)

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
- **Other models**: `BattleProgress`, `WorkshopState`, `MiloOutfit`, `AppSettings`,
  `ActiveSessionRecord`, `DayKey`.
- Coverage floor: **90 % lines** (`bash scripts/ci_coverage_core.sh`); current run is recorded in
  CI job summary.

## 3. App unit tests (`ToothBrushHeroTests`, 87 tests)

Using fakes (`TestDoubles.swift`: clock, store, speech, audio, haptics, audio session/events,
announcement and active-session recorders):

- `AppModelTests` (33): dependency injection/settings, voice/audio forwarding, ducking, voice
  availability, completion/persistence, save/load warnings, workshop/wardrobe mutations, reset,
  clock-derived streak/today state, midnight/timezone notifications, parent-gate persistence and
  lockout across relaunch, active-session lifecycle/expiry, and morning/evening slots, daily cap
  and weekly truce via the model.
- `SessionOrchestratorTests` (25): start/idempotence, monotonic timing, zone announcements and
  banners, pause/resume/background audio, stop/quit, finish once, coin delay, active-session
  persistence, restored sessions, publish-only-on-visible-change, VoiceOver announcements.
- `AudioInterruptionPolicyTests` (5) and `AudioCoordinatorTests` (8): interruption decisions,
  session activation/deactivation, retries, effects/music toggles, route loss.
- `ContrastTests` (6): WCAG AA checks for text/alert/background contrast tokens.
- `SpeechLanguageTests` (2): preferred localization → TTS language mapping and identifiers.
- `MotionPolicyTests` (5): Reduce Motion resolution (system or UI-test fast mode) and when the
  progress ring's 30 fps timeline is paused (#20).
- `LaunchOptionsTests` (3): `ZP_UI_TEST_*` parsing, including `ZP_UI_TEST_FAST` (Debug only).

## 4. UI tests (`ToothBrushHeroUITests`, 11 tests)

Split across `SessionFlowUITests` (session lifecycle, 6 tests) and `HomeAndSettingsUITests`
(5 tests) on a shared `UITestCase` base. Strategy, timings and the flake policy are in
[testing.md](testing.md).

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
- `testNormalAnimationsSmoke`: the only test without fast mode; real animations and the full 3 s
  celebration delay still lead from a finished session back to Home.

UI tests use the `ZP_UI_TEST_*` environment shortcuts (Debug builds only; compiled out of Release
and checked by `scripts/ci_release_checks.sh`). `ZP_UI_TEST_FAST=1` forces Reduce Motion and
shortens the celebration delay to 0.25 s.

## 5. Static, localization and CI gates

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
  `ios-tests` (build, 87 unit tests, 11 UI tests, app coverage ≥ 90 % for the selected app logic
  files, Release hooks/privacy checks).
- Local pipeline: `bash scripts/ci_local.sh` (core + static), optional `--core-remote HOST`
  (pinned Swift container) and `--mac-host HOST` for the iOS stages; report in
  `build/local-ci/latest/summary.md`.

## 6. Manual device checklist (iPhone 12 Pro Max)

CI cannot replace a signed install on physical hardware. The device checks in the CI `ios-tests` job prove that
`DEVELOPMENT_TEAM` resolves from the gitignored `Config/Local.xcconfig` and that the app compiles
for the device SDK; the steps below are the owner acceptance pass on the iPhone.

### Build and install

- [ ] `bash scripts/setup_local_signing.sh <TEAM_ID>` (or an existing local `Config/Local.xcconfig`)
      is used; no Team ID or certificate is committed.
- [ ] Xcode signs a Debug build for the iPhone 12 Pro Max; the app installs and launches.
- [ ] `bash scripts/ci_device_checks.sh` passes locally (or the CI `ios-tests` job is green);
      the placeholder Team ID does not leak into tracked files.
- [ ] Setup, Developer Mode, trust and troubleshooting steps in
      [docs/development.md](development.md) match the actual device experience.

### Core flows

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
- [ ] Settings toggles and reset persist after relaunch; storage warning appears for a corrupted
      save (verify backup key in UserDefaults).
- [ ] Privacy card and `docs/privacy.md` match the data actually stored.

### Audio & voice

- [ ] Call/Siri interruption: march pauses; after interruption with shouldResume it continues;
      voice announcements still work.
- [ ] AirPods disconnect: march pauses and does not blast through the speaker.
- [ ] Background music from another app is ducked during a session and released after leaving or
      backgrounding the app.
- [ ] Missing voice hint appears when no voice for the app language is installed.

### Accessibility & localization

- [ ] Dynamic Type AX sizes: Home/Settings/Rewards/Parent gate scroll and remain usable; timer and
      celebration HUDs are capped at xxxLarge and do not clip.
- [ ] VoiceOver: timer ring is one element with remaining time/zone/gate value; start, zone,
      pause, resume, finish announcements; sticker actions (move/remove) and 44 pt remove target.
- [ ] Reduce Motion: Milo does not bob, no confetti, no spring/position animations.
- [ ] English, German and Chinese: key screens, spoken announcements and app display name.
- [ ] Contrast: secondary text, alert copy and icons are readable on light cards.
- [ ] Accessibility Inspector pass (manual, Mac).

### Manual/CI notes

- Instruments before/after numbers (SwiftUI/Time Profiler/Energy) are a manual step; the repository
  includes publish-only-on-visible-change tests and a finite confetti burst.
- Xcode Organizer archive + Generate Privacy Report (manual on Mac).
