# Copilot instructions — Tooth Brush Hero

Repository-wide guidance for GitHub Copilot (and any AI coding assistant). The full instructions
are in [AGENTS.md](../AGENTS.md); read it before proposing changes. `CLAUDE.md` at the repo root is
a pointer for Claude Code.

## What this project is

- Offline, account-free tooth-brushing timer for children, SwiftUI, iOS 17+, portrait iPhone
  (reference device: iPhone 12 Pro Max). Public MIT repository.
- `BrushCore/` is a pure Swift package (no UIKit/SwiftUI) tested on Linux: schedules, session state
  machine, rewards/streaks, persistence, parent gate.
- `ToothBrushHero/` is the iOS app target: SwiftUI views, audio/speech, haptics, localization.
  Tests live in `ToothBrushHeroTests/` and `ToothBrushHeroUITests/`.
- Copy is localized in `ToothBrushHero/Resources/Localizable.xcstrings` (English source, German,
  Simplified Chinese) and `InfoPlist.xcstrings` (app name). TTS follows the app language.
- Key docs: [architecture](../docs/architecture.md), [development](../docs/development.md),
  [testing](../docs/testing.md), [test plan](../docs/test-plan.md),
  [localization](../docs/localization.md), [privacy](../docs/privacy.md),
  [contributing](../CONTRIBUTING.md).

## Commands

```bash
bash scripts/format.sh              # swift-format in place (.swift-format)
bash scripts/lint.sh                # swift-format lint --strict
bash scripts/ci_static_checks.sh    # parse, lint, ShellCheck, Python, docs/links, privacy, ...
bash scripts/ci_coverage_core.sh    # BrushCore tests + >= 90 % line coverage
bash scripts/ci_local.sh --skip-mac # core + static on Linux/macOS
```

macOS-only commands (cannot run on Linux): `scripts/ci_ios_test.sh`, `ci_coverage_ios.sh`,
`ci_release_checks.sh`, `ci_device_checks.sh`, `ci_analyze.sh`, `ci_xcodegen_drift.sh`. GitHub
Actions is the authoritative macOS gate; do not claim iOS tests passed without a green run.

## Repo conventions

- **Secrets/local data:** never include Team IDs, certificates, provisioning profiles, internal
  hostnames, usernames or absolute machine paths in code, commits, issues, PRs, logs or screenshots.
  `Config/Local.xcconfig` is gitignored and must stay that way; local signing is set with
  `bash scripts/setup_local_signing.sh <TEAM_ID>` or copied from `Config/Local.xcconfig.example`.
- **Time:** session timing uses the injected monotonic clock (`AppClock.uptime`), never `Date()`.
  Calendar/day-part logic uses the injected `AppClock.now` and `Calendar`.
- **Architecture:** put pure logic in `BrushCore`; keep audio/speech/haptics/time/storage behind the
  protocols (`AppClock`, `SpeechAnnouncing`, `AudioPlaying`, `HapticFeedback`, `ProgressStore`) so
  tests use fakes. No network, analytics, ads or new third-party dependencies.
- **Persistence:** use `ProgressStore` and tolerant `Codable` models. Keep existing saves readable;
  corrupt payloads are backed up, not overwritten. Breaking saved data needs a migration + MINOR
  version bump.
- **Localization:** every user-facing string needs English (source), German and Simplified Chinese
  entries in the String Catalog. Keep existing German copy stable when refactoring. Use format
  strings/complete sentences, not concatenated fragments. Run `python3 scripts/check_localization.py`.
- **Accessibility:** keep accessibility identifiers stable (UI and screenshot tests depend on
  them); put identifiers on leaf controls. Preserve VoiceOver labels/values, Dynamic Type, contrast
  and Reduce Motion behaviour.
- **Debug hooks:** `ZP_UI_TEST_*` environment variables are parsed only inside `#if DEBUG` in
  `ToothBrushHero/App/LaunchOptions.swift`; they must not affect Release builds. Keep the normal
  animation smoke test working.
- **Xcode project:** `project.yml` is the source of truth; regenerate with XcodeGen 2.49.1 and
  commit `ToothBrushHero.xcodeproj`. Never hand-edit the `.pbxproj`. Warnings are errors and
  `swift-format` lint is strict.
- **Xcode 27 catalogs:** `STRING_CATALOG_GENERATE_SYMBOLS` is deliberately `NO` in `project.yml`;
  do not re-enable it unless catalog keys become valid Swift symbols.
- **Tests:** add focused tests for behaviour changes; do not delete/weaken tests, coverage floors or
  CI checks. Do not add fixed sleeps to fix UI-test flakiness — use `UITestCase` wait helpers /
  `waitForExistence` and follow [docs/testing.md](../docs/testing.md).

## Workflow expectations

- Issue first for bugs/features/non-trivial changes; use the templates in `.github/ISSUE_TEMPLATE/`.
- Branch from `main` as `type/number-slug` (e.g. `fix/42-timer-pause`, `docs/16-ai-agent-instructions`),
  use Conventional Commits, open a PR with the template, and link the issue (`Closes #NN` when done).
- `main` is protected: PR required, `ci-required` required check (docs-only changes skip the macOS
  job), resolved conversations, squash merge only. Never push directly to `main` or force-push.
- Update docs and `CHANGELOG.md` `[Unreleased]` for user-facing or workflow changes. Tags and
  releases are maintainer-only (`scripts/bump_version.sh`); do not bump versions unless asked.
- Definition of Done (details in [AGENTS.md](../AGENTS.md)): tests pass, lint/static checks clean,
  coverage floors met, no warnings or secrets, localization complete, docs/changelog updated, PR CI
  green and issue acceptance criteria met with evidence.
