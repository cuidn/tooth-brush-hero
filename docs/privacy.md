# Privacy statement / Datenschutzerklärung

> Short version: **Everything stays on this device.** No accounts, no advertising, no tracking
> services and no internet connection.

## 1. What data is stored?

Only locally in `UserDefaults` (JSON) on the iPhone:

| Data | Purpose |
| --- | --- |
| Coins, completed sessions, daily counters (`completedDays`, `sessionsByDay`) | Progress and rewards |
| Morning/evening completion sets (`morningDays`, `eveningDays`), week of the last streak truce (`lastFreezeWeek`), last completion day | "Days in a row", morning/evening routine, weekly truce |
| Unlocked trophies and best streak | Trophy album and streak record |
| Settings (2/3 minutes, voice, tones, music, puzzle grid size) | App behaviour |
| Mosaic stickers (`workshop`) | Mosaic workshop free mode |
| Puzzle progress (`workshop.puzzle`: picture, grid size, tile placements, completion time) | Mosaic workshop puzzle mode |
| Milo's wardrobe (`outfit`) | Selected appearance |
| Parent-gate failure counter and lockout deadline (`parentGate`) | Protect the parent area from guessing |
| In-progress session (`activeSession`: schedule, elapsed, saved time) | Continue after app termination (2-hour window) |

The app does **not** collect names, addresses, email addresses, photos, contacts, location data,
device identifiers or usage analytics. No data leaves the device. There are no servers, accounts,
analytics or advertising SDKs.

## 2. Deleting data

- Parents → "Reset progress" clears all progress data, including any recovery copies.
- Deleting the app removes all locally stored data.
- The app does not create a cloud backup; device backups (iCloud/iTunes) are controlled by the
  device owner.

## 3. Permissions and APIs

- No network permission or network code.
- `PrivacyInfo.xcprivacy` is bundled: `NSPrivacyTracking = false`, no tracking domains, no
  collected data, and `UserDefaults` accessed with reason **CA92.1**.
- The app uses `AVSpeechSynthesizer` (system TTS) and `AVAudioSession` for voice/effects; no
  microphone or camera access is requested.

## 4. Children's privacy

The app is designed for children and follows data-minimisation principles: no accounts, no
tracking, no ads, no external links or purchases. Progress and settings are stored locally and
remain under the parent's control via the parent area and "Reset progress". App Store Kids
Category checklist (for a future release): no third-party analytics/ads, no personal data
collection, no social features or external links, parent gate before settings, privacy policy
link, age-appropriate content. `ITSAppUsesNonExemptEncryption = false`.

## 5. Changes

This statement will be updated before publishing features that add data processing (e.g. local
reminders or parent exports). Last updated: v0.1.0 (December 2026).

For privacy questions, open an issue in this repository.
