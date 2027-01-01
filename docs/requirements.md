# Requirements

Version 0.1.0. The app is a German/English/Chinese offline tooth-brushing timer for children aged
roughly 7–8, with a parent area protected by a math gate.

## 1. Goals

- Make a 2–3 minute brushing routine engaging and easy to follow without reading.
- Reward consistency without encouraging excessive brushing: at most two rewarded sessions per
  local day, morning/evening awareness, and a weekly streak truce.
- Keep the child's data local; no accounts, ads, tracking or network.
- Be usable in English, German and Simplified Chinese, including voice and VoiceOver.
- Provide a maintainable, tested SwiftUI/`BrushCore` codebase for an open-source iOS project.

## 2. Functional requirements

### FR-1 Home

- Greeting, coin counter, streak counter, Milo mascot, today's brushing status, morning/evening
  slot pills and a start button.
- Greeting adapts to completed slots, e.g. "The barbarians will be back tonight!" after a morning
  session and "Both rounds complete" after both.
- If a saved session is under 2 hours old, show a "Resume brushing?" card with elapsed/total time,
  "Continue brushing" and "Start over"; starting fresh discards the saved record.
- If the streak is 0 but a best streak exists, show "New campaign! Your record: X days in a row".
- Entry points to Rewards, Parents and Milo's wardrobe.

### FR-2 Brushing session

- Modes: 3 minutes (6 areas) or 2 minutes (4 quadrants), each area 30 seconds.
- Screen: pause button, title, subtitle, progress ring, mascot, countdown, current area, gate
  progress (`Gate x of y`), surface guide, mouth map, mosaic frieze.
- Technique guidance (#6): each 30 s area is divided into equal steps, outside → inside → chewing
  surfaces (thirds; the two front areas have no chewing surface and use halves). The surface
  guide shows the applicable steps with the current one highlighted and a one-line hint. Each step
  change gives a short spoken cue (voice guidance on), a light haptic and a VoiceOver
  announcement; the zone announcement already names the first surface. The surface derives from
  the time inside the area, so pausing, restoring and the schedule are unaffected.
- Start: banner "Defend gate 1!" and spoken start announcement. Each transition plays the horn,
  haptic and a localised announcement/banner.
- Timer uses a monotonic clock; changing the system time/timezone/DST cannot change the session
  duration. The calendar day for rewards is taken at completion.
- Pause: freezes the timer; overlay with "Continue brushing" and "Stop". Leaving the app
  (background) pauses and saves the session; `.inactive` (Control Center/system alert) does not.
- Stop requires confirmation and shows already-brushed progress with friendly copy; no partial
  coins/awards are granted.
- Completion: celebration screen, announcement, triumph horn, success haptic and one completion
  reward.
- Session in progress is persisted (schedule, elapsed, savedAt) and offered for restoration for
  2 hours; restored sessions start paused and can award only once.
- The screen stays awake while brushing/celebrating; the idle timer is restored on pause, finish,
  background and exit.

### FR-2b First-run introduction and parent re-brush reminder (#6)

- Three pages on first launch (story, how brushing works, for parents), skippable on the first two
  pages, cross-faded (instant with Reduce Motion), capped Dynamic Type, one modal VoiceOver group.
  Completing or skipping persists `onboardingCompleted`; players of earlier versions (saves with
  completed sessions) never see it. The parent settings can show it again.
- Parent settings: "Remind parents to re-brush" (off by default). When on, the celebration shows a
  short note that grown-ups should look and re-brush together. No age claim is made in the app and
  nothing about the re-brush is recorded.
- Copy is draft text pending a dental/pedagogical review, see
  [localization.md](localization.md#guidance-copy-pending-review).

### FR-3 Celebration

- Confetti (finite burst, disabled under Reduce Motion), Milo celebration, title/subtitle, reward
  pills, completed mosaic, new-trophy card, continue button (appears after ~3 s).
- Daily cap: no coin pill; show "You are already a hero for today!" and the cap explanation.
- Streak notice: "Truce! Your streak stays alive." for a forgiven day, or "New campaign! Your
  record: X days in a row" after a reset. These notices are mutually exclusive with the cap card.

### FR-4 Rewards

- Coins, current/best streak, 14-day history with two dots per day (morning/evening), trophy album
  with 8 Roman ranks, mosaic workshop entry.
- Daily cap: at most 2 rewarded sessions per local day; 3rd+ sessions are still completed and
  celebrated but give no coins, badge progress, slot fills or streak changes. The cap resets at
  local midnight.
- Morning/evening: local time before 14:00 is morning, from 14:00 is evening. A rewarded session
  marks the corresponding slot. Old saves approximate slots from daily counts (2+ → both, 1 →
  morning); coins/badges/streaks are preserved.
- Streak: first completion → 1; consecutive local day → +1; same day → unchanged; exactly one
  missed day (gap of 2) with the week's forgiveness unused → +1 and consume the forgiveness;
  other gaps → reset to 1, keep best streak, show encouraging copy. Forgiving does not consume on
  unrecoverable gaps. The week starts on Monday, independent of locale.
- Badges: first brushing, 5/10/30 completions, 2 sessions in one day, 3/7/14-day best streak.
  Badges are never revoked.
- Workshop (free mode): place/move/remove/clear unlocked sticker medals on a mosaic (max 40
  placements, persisted); stickers have accessibility move/remove actions and 44 pt remove target.
- Workshop (puzzle mode, #43–#48): rebuild a picture from a shuffled grid of tiles. Two pictures
  are available: the 1000×1000 Arena, and the Legionary helmet (`PuzzleHelmet`, 960×960: a
  dedicated 96×96-tessera picture in the same Roman palette: a centurion helmet (red crescent
  crest on a steel holder, visor, brass band with rivets, cheek plates) on a glowing disc inside a
  laurel wreath, on a maroon lattice with a different ornament in each corner, so the tiles are easy to tell apart). The picture is chosen on the puzzle start
  card and can be changed with "Change picture". Grid sizes 4×4, 6×6 and 8×8 (default 8×8,
  chosen by parents in Settings). Tap a tray tile to select it, then tap its board slot; wrong or
  occupied slots are rejected without penalty. Progress (including the chosen picture) and the
  first completion date are persisted in `workshop.puzzle`; a completed puzzle can be started
  again with a new shuffle. No coins, badges, timers, scores or network. The puzzle is available
  from the same Rewards → Mosaic workshop entry and has no extra gating.
- Wardrobe: 10 unlockable Milo items in three slots with unlock thresholds and previews; only
  unlocked items can be selected; selection is persisted.

### FR-5 Parent area & parent gate

- Multiplication gate (11…19 × 3…9) before any parent setting.
- Failure throttling: same question during retries; neutral error copy; 3rd failure 30 s, 4th
  60 s, 5th+ 300 s lockout; countdown, disabled field/submit, auto re-enable at expiry; wrong
  answers do not regenerate the question; failure/lockout state persists across relaunches and is
  cleared on success or progress reset.
- Settings: 2/3-minute mode, spoken guidance, tones, Roman march, reset progress (confirmation),
  parent tips, privacy statement, app version.
- Storage warning card when progress could not be read/saved.
- Voice guidance hint when no voice for the current app language is installed.

### FR-6 Localization & accessibility

- English (source), German and Simplified Chinese UI, VoiceOver labels/announcements and spoken
  TTS messages. App display names: Tooth Brush Hero / Zahnputzheld / 刷牙小英雄.
- TTS voice is chosen for the current app language (`de-DE`, `en-US`, `zh-CN`), preferring
  enhanced/premium voices.
- Dynamic Type for text (reading screens up to 2×; fixed timer/celebration/mouth-map HUDs capped at
  `xxxLarge`); contrast-checked text tokens (WCAG AA); Reduce Motion for mascot/confetti/banner/
  celebration/reduce animations; timer ring has one VoiceOver element with remaining time, zone and
  gate progress; VoiceOver announcements for start/zone/pause/resume/finish.
- Puzzle accessibility: reference image, board, slots and tray tiles have VoiceOver labels/values
  and hints; the puzzle is operable by tapping (no drag required); completion is announced; text
  scales, touch targets follow the layout (44 pt where the grid allows), and Reduce Motion is
  respected.
- No in-app language picker; the iOS system/per-app language setting applies.

### FR-7 Audio

- German/English/Chinese TTS announcements and best installed language voice; missing-voice hint.
- Short effects (horn, triumph, coin) preloaded; optional looping 30-second Roman march.
- Audio session activated for sessions, released with `notifyOthersOnDeactivation` when leaving or
  backgrounding; interruptions and headphone disconnect handled; speech ducks the march.

### FR-8 Privacy

- All data local in `UserDefaults`; no network, accounts, ads, tracking SDKs or data collection.
- Saved: coins, completed sessions, streaks, completion days, sessions per day, morning/evening
  days, weekly forgiveness week, badges, settings (including the puzzle grid size), mosaic
  placements, puzzle progress/completion including its picture (`workshop.puzzle`), Milo outfit,
  parent-gate
  failure/lockout state, and active session record.
- Delete data via "Reset progress" or by deleting the app. `PrivacyInfo.xcprivacy` declares
  UserDefaults/CA92.1 and no tracking/collected data. See `docs/privacy.md`.

## 3. Non-functional requirements

- iOS 17+, iPhone, portrait only, optimised for iPhone 12 Pro Max and usable on smaller phones.
- Offline; no third-party SDKs.
- App tests and core tests in CI; coverage floors: BrushCore ≥ 90 % lines, app logic ≥ 80 %.
- Maintainable structure: pure `BrushCore`, dependency injection, local pipeline/CI parity.
- License: MIT.

## 4. Out of scope

- Android/iPad/Watch, accounts/cloud sync, ads, telemetry.
- Parent confirmation, CoreMotion "real brushing" detection, a 4-hour minimum gap between sessions,
  or a weekly "X/7 days" headline metric (considered and deliberately not implemented).
- Puzzle extras: timed/scored puzzle modes, leaderboards, paid puzzle packs, additional puzzle
  images beyond the Arena and the Legionary helmet, or sharing/online play (the puzzle is a local
  free-play mode only).
- Notifications/reminders, session history export, multi-child profiles, additional languages,
  in-app language picker, evening/dim theme, App Store listing (the repository is source-only).

## 5. Assumptions & constraints

- Source language for localization is English; German copy mirrors the original app wording where
  practical.
- Signing Team ID is never committed; contributors use the gitignored `Config/Local.xcconfig`.
- The version starts at 0.1.0 for the public repository; the old private project is archived.
