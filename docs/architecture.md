# Architecture

## Overview

Tooth Brush Hero is split into a pure Swift package (`BrushCore`) and a SwiftUI iOS app target
(`ToothBrushHero`).

- `BrushCore` has no UIKit/SwiftUI dependency and is tested on Linux. It owns schedules, the
  session state machine, rewards/streaks, persistence models and the parent-gate guard.
- `ToothBrushHero` owns the UI, audio/voice, haptics, localization, timers and injected services.
- Dependencies are injected through small protocols (`AppClock`, `SpeechAnnouncing`,
  `AudioPlaying`, `HapticFeedback`, `ProgressStore`) so orchestration is unit-testable with fakes.

## BrushCore

### Schedule and session

- `BrushMode` (`twoMinutes`, `threeMinutes`) defines the zone IDs and default zone duration (30 s).
- `BrushSchedule` is an ordered list of `BrushZone`; it maps elapsed time to the current zone and
  is `Codable` (empty schedules fail decoding, invalid decoded durations fall back to 30 s).
- `BrushSession` is a value-type state machine driven by an injected **monotonic** `TimeInterval`
  (`AppClock.uptime`, based on `ProcessInfo.systemUptime`). It does not use the wall clock, so
  changing the system time, timezone or DST cannot finish or stretch a session. `elapsed`,
  `remaining` and `snapshot(at:)` are clamped and pause-aware.
- `BrushSession.init?(schedule:restoringElapsed:now:)` restores a persisted session in the paused
  state at the saved elapsed time; the pause after restoring is counted on the first resume.
- `SessionSnapshot` contains state, elapsed/remaining, progress, zone index/count, current zone
  and zone progress. The UI renders only this snapshot.
- `BrushSurface` (`outer`, `inner`, `chewing`) and `ZoneID.surfaces` describe the steps inside an
  area; `BrushZone.surfaceIndex(atZoneElapsed:)` splits the area into equal steps, and
  `SessionSnapshot.surface`/`surfaceIndex` expose the current one. Nothing is persisted: the
  surface is derived from the elapsed time, so restore and pause need no extra state (#6).
- `BattleProgress` derives gate/story state from a snapshot; it has no side effects.

### Rewards

Badge and wardrobe unlocks declare `UnlockRequirement` values in BrushCore. The same values
drive unlock checks and localized requirement copy. Streak requirements use the best streak,
while the two-session requirement uses the highest count on any single day.

`RewardState` (persisted in `AppProgress`) contains:

- `coins`, `completedSessions`, `currentStreak`, `bestStreak`, `lastCompletedDay`
- `completedDays`, `sessionsByDay`, `unlockedBadges`
- `morningDays` / `eveningDays`: days completed in each slot (morning is before 14:00 local time,
  evening from 14:00)
- `lastFreezeWeek`: Monday of the week in which the weekly streak forgiveness was consumed

`RewardEngine.recordCompletion(state:at:calendar:)` returns a `CompletionReward` and applies:

1. **Daily reward cap**: at most 2 rewarded sessions per local day. A 3rd+ session returns
   `isRewardCapped = true`, `coinsEarned = 0` and changes no state at all (no coins, counters,
   slots, badges or streak). The cap resets at local midnight.
2. **Streak**: first completion → 1; next day → +1; same day → unchanged; one missed day
   (gap of 2) and the current Monday-based week's forgiveness is available → +1, consume the
   week, `isStreakForgiven = true`; any larger gap or a gap of 2 with the forgiveness used →
   reset to 1, keep `bestStreak`, `streakWasReset = true` (a gap that cannot be forgiven does not
   consume the weekly forgiveness); a completion dated before `lastCompletedDay` (clock turned
   back) leaves the streak unchanged.
3. **Badges**: newly met requirements are appended and never revoked. A capped session does not
   unlock badges.
4. **Day-part slots**: a rewarded completion inserts its day in `morningDays` or `eveningDays`.

`activeStreak(of:at:calendar:)` shows the current streak today/yesterday and also when exactly one
day was missed and this week's forgiveness is still available. `DayKey.weekStartMonday` computes
the Monday of a week using the day number (locale-independent).

Legacy decoding: saves without `morningDays`/`eveningDays` derive the sets from `sessionsByDay`
(2+ sessions/day → both slots, 1 session → morning; a documented approximation). Coins, badges and
streaks are preserved; `lastFreezeWeek` defaults to nil. All new fields are decoded tolerantly.

### Persistence

- `ProgressStore` is a protocol (`load() throws`, `save(_:) throws`, `reset()`); the production
  implementation stores JSON in `UserDefaults` under `zahnputzheld.progress.v1`.
- Corrupt payloads are not silently discarded: the raw data is copied to
  `<key>.corrupt.<epoch>` (latest only), the main key is left untouched and `load()` throws
  `ProgressStoreError.corruptPayload(backupKey:)`. Encoding failures throw `.encodingFailed`.
  `ProgressRepository` logs failures with `os.Logger` and exposes the observable `storageWarning`.
- `AppProgress` has `schemaVersion = 2`, tolerant decoding for all nested models, and an optional
  `activeSession` record (schedule, elapsed, savedAt) for session recovery.
- `AppSettings`: mode, voice, sound, music; every key decodes with a default.

### Parent gate

`ParentGateChallenge` is a multiplication question (11…19 × 3…9). `ParentGateGuard` persists the
failure counter and lockout deadline: 3rd failure → 30 s, 4th → 60 s, 5th+ → 300 s; success clears
the guard. The guard is stored in `AppProgress.parentGate` and survives relaunches.

The Home subtitle formats the current schedule’s total duration and zone count, including
shortened test schedules. Shared SwiftUI styles retain Dynamic Type scaling for text while
keeping illustration symbols proportional to their artwork.

## App layer

### Stores and the AppModel composition root (#8)

`AppModel` is a thin `@MainActor @Observable` composition root (under 100 lines). It wires the
injected services (`AppClock`, `SpeechAnnouncing`, `AudioPlaying`, `HapticFeedback`,
`ProgressStore`, `LaunchOptions`) and exposes only cross-store operations plus
`schedule`/`celebrationDelay`/`forcesReducedMotion`. The state and behaviour live in focused
observable types:

- `ProgressRepository` is the single persistence entry point. It owns the persisted slices
  (`RewardState`, settings fields, onboarding flag, parent-gate guard, workshop, outfit, active
  session), loads/saves `AppProgress`, keeps the observable `storageWarning`, applies the
  Debug-only launch hooks and discards an expired session at launch. `persist()` composes the
  current slices; every store mutator calls it once.
- `AppDateContext` owns the injected calendar, `dayRevision`, and the `NSCalendarDayChanged` /
  `NSSystemTimeZoneDidChange` / significant-time observers. Derived day values in `RewardsStore`
  read `dayRevision`/`calendar` so midnight and time-zone changes still re-render their views.
- `RewardsStore`: coins, active/best streak, today's sessions, morning/evening slots, unlocked
  badge list, `completeSession(at:)` (awards once, consumes any active session and saves once) and
  14-day history.
- `SettingsStore`: each setting is a separate observable property (`mode`, `voiceEnabled`,
  `soundEnabled`, `musicEnabled`, `rebrushReminder`), plus onboarding completion/replay, parent-gate
  guard/lockout, voice availability lookup (off the main thread), and audio/speech side effects.
  Changing the mode also clears a pending active session.
- `WorkshopStore`: mosaic placements and `place`/`move`/`remove`/`clear` for unlocked badges.
- `WardrobeStore`: Milo's selection and the sanitised `outfit`; selection validates unlocks.
- `SessionRecoveryStore`: the active-session record and the 2-hour `restorableSession` window;
  expired records are discarded and persisted at launch.

Observation tracks the store properties a view actually reads. Moving a sticker only invalidates
views reading the workshop state; toggling voice guidance does not invalidate a view that only
reads the brushing mode; completing a session does not invalidate the workshop. Views use
`@Environment(AppModel.self)` and read `model.rewards`, `model.settings`, `model.workshop`,
`model.wardrobe` or `model.sessionRecovery` directly.

### Session orchestration

`SessionOrchestrator` (injected into `SessionView` by `RootView`) owns the session timer and all
session side effects:

- `start()` activates audio, starts the march and announces the first zone; a restored session
  waits paused until the child taps "Continue brushing".
- `tick()` runs at 5 Hz from the view's `.task(id: state)`; the task stops when paused/finished.
  The published snapshot changes only when the displayed second (`ceil(remaining)`), zone or state
  changes (roughly once per second); the ring reads `progressNow()` from its own `TimelineView`.
- On pause/resume/background/zone change/finish/stop it coordinates speech, audio, haptics,
  VoiceOver announcements and active-session persistence.
- The session guide pairs the current area and surface. Spoken and VoiceOver start, zone, surface
  change and resume cues lead with that same pair. A restored session initializes the march on
  resume if music is enabled.
- A session-in-progress record is saved on pause, background, zone change and every 5 completely
  brushed seconds; `stop()` keeps it, `quit()`/completion clear it. Completion awards once.
- `SpeechCoach` selects a voice for the app language (de-DE, en-US, zh-CN) and chooses quality
  (premium > enhanced > default) with an exact-locale preference. `AudioCoordinator` owns the
  AVAudioSession: activate once, deactivate with `notifyOthersOnDeactivation` on background/exit,
  preload effects, loop the 30 s march, duck while speech is active, pause on interruptions and
  route loss. `AudioInterruptionPolicy` contains the pure interruption state machine.

### UI

- `RootView` hosts `HomeView` in a `NavigationStack` and presents `SessionView` via
  `fullScreenCover(item: SessionRequest)` (the item carries an optional restored record).
- `OnboardingView` is an overlay on `RootView` shown while `SettingsStore.onboardingCompleted` is
  false (a single presentation, so it cannot collide with the session cover); `SettingsStore`
  exposes `completeOnboarding()`/`replayOnboarding()` and `setRebrushReminder(_:)` (#6).
- `SessionView` is split into `SessionHeaderView`, `SessionRingSection` (with `LiveProgressRing`),
  `SurfaceGuideView`, `SessionZoneBarView` and `SessionPauseOverlayView`; `MouthMap` and `MosaicFrieze` are separate
  components. The ring+time+zone+gate is one Accessibility element (`timerRing`).
- Views read copy through English source keys in `Strings.swift` / String Catalog; German and
  Simplified Chinese translations live in `Localizable.xcstrings`; display names in
  `InfoPlist.xcstrings`. See `docs/localization.md`.
- Accessibility: Dynamic Type via `.scaledFont` (with caps for fixed HUD compositions), contrast
  tokens (`textSecondary`, `textTertiary`, `textAlert`), Reduce Motion handling, VoiceOver
  announcements and sticker accessibility actions.

## Testing and CI architecture

- `BrushCore` has XCTest coverage of all pure logic (Linux). The app layer has fake-based unit
  tests (`AppClock`, speech, audio, haptics, store) and XCUITests for user flows.
- Local pipeline (`scripts/ci_local.sh`): core tests/coverage, static/localization checks and an
  optional macOS stage over SSH/rsync. GitHub Actions mirrors the jobs with GitHub-hosted runners,
  plus a static-check job; coverage floors are 90 % lines for BrushCore and 90 % for selected app
  logic files (AppModel, the observable stores/repository/date context, SessionOrchestrator,
  AudioInterruptionPolicy, SpeechLanguage, LaunchOptions and MotionPolicy).

## Known limitations / deliberate choices

- Session timer is monotonic; wall-clock/reward anti-cheat is out of scope (local kids app).
- Streak uses the "at least one rewarded session per day" rule; both morning and evening slots are
  tracked for guidance but not required for the streak.
- If both rewarded sessions happen before 14:00, the evening slot stays open while the daily cap
  is already reached; an evening session would be capped (documented).
- Light appearance only; the celebration/timer HUD caps Dynamic Type at `xxxLarge`.
- No server, accounts, ads, tracking or network access.
