# AGENTS.md

Instructions for AI coding agents and contributors working on **Tooth Brush Hero**. Read this file
before changing anything; it is the source of truth for conventions and workflow. `CLAUDE.md` and
`.github/copilot-instructions.md` are thin pointers to this file.

## Project at a glance

- An offline, account-free tooth-brushing timer for children. SwiftUI, iOS 17+, portrait iPhone;
  reference device is the iPhone 12 Pro Max.
- `BrushCore/`: pure Swift package (no UIKit/SwiftUI), testable on Linux. Owns schedules, the
  session state machine, rewards/streaks, persistence models and the parent gate.
- `ToothBrushHero/`: iOS app target. Owns SwiftUI views, audio/speech, haptics, localization,
  timers and injected services. `ToothBrushHeroTests/` has app unit tests with fakes;
  `ToothBrushHeroUITests/` has XCUITests (plus an opt-in screenshot test).
- Languages: **English is the source language**, with German (`de`) and Simplified Chinese
  (`zh-Hans`) translations in String Catalogs. TTS follows the app language (`de-DE`, `en-US`,
  `zh-CN`).
- Tests at time of writing: 194 BrushCore, 154 app unit, 26 UI tests (24 regular + 2 opt-in
  screenshots). Floors: BrushCore ≥ 90 % line coverage, app logic ≥ 90 %
  (`scripts/ci_coverage_core.sh`, `scripts/ci_coverage_ios.sh`).
- The repository is public and MIT-licensed. Everything committed is visible to everyone.

## Repository map

| Path | Purpose |
| --- | --- |
| `BrushCore/` | Pure domain package and its tests |
| `ToothBrushHero/App/` | `AppModel`/observable stores, `ProgressRepository`, `AppDateContext`, `SessionOrchestrator`, `AppClock`, `LaunchOptions`, `Strings` |
| `ToothBrushHero/Services/` | `SpeechCoach`, `AudioCoordinator`, `PlaybackProtocols`, haptics |
| `ToothBrushHero/Views/` | Screens and reusable components |
| `ToothBrushHero/Resources/` | Assets, sounds, `Localizable.xcstrings`, `InfoPlist.xcstrings` |
| `ToothBrushHeroTests/`, `ToothBrushHeroUITests/` | App unit tests and XCUITests |
| `scripts/` | CI, lint/format, signing setup, static/localization/docs checks, asset generators |
| `docs/` | Documentation index, architecture, requirements, development, testing, localization, privacy, ADRs |
| `project.yml` | XcodeGen definition — the source for the committed `.xcodeproj` |
| `Config/Shared.xcconfig` | Committed build config; optionally includes the gitignored local signing file |
| `.github/` | CI workflows, issue/PR templates, CODEOWNERS, Dependabot, security policy |

Start with [README.md](README.md), [docs/architecture.md](docs/architecture.md),
[docs/development.md](docs/development.md) and [docs/testing.md](docs/testing.md) (which also holds
the manual device checklist). The documentation index is [docs/README.md](docs/README.md).

## Commands (run from the repository root)

Formatting, lint and static checks:

```bash
bash scripts/format.sh              # swift-format in place (.swift-format, 4 spaces, 120 cols)
bash scripts/lint.sh                # swift-format lint --strict (what CI runs)
bash scripts/ci_static_checks.sh    # parse, lint, ShellCheck, Python compile, docs, links, privacy, ...
```

BrushCore (Linux or macOS; Swift 6.2):

```bash
swift test --package-path BrushCore
bash scripts/ci_coverage_core.sh    # tests + >= 90 % line coverage
```

macOS only (Xcode is required; Linux cannot run these):

```bash
bash scripts/ci_ios_test.sh         # build + app unit tests + UI tests on a simulator (ZP_TEST_TIER=fast: smoke UI tests only)
bash scripts/ci_coverage_ios.sh     # app logic coverage floor >= 90 %
bash scripts/ci_release_checks.sh   # Release build: privacy manifest and DEBUG-hook checks
bash scripts/ci_device_checks.sh    # placeholder Team ID + generic/platform=iOS device-SDK build
bash scripts/ci_analyze.sh          # xcodebuild analyze
bash scripts/ci_xcodegen_drift.sh   # project.yml vs committed Xcode project (XcodeGen 2.49.1)
```

Other useful commands:

```bash
bash scripts/ci_local.sh --skip-mac   # core + static checks on this machine
ZP_MAC_HOST=<mac-host> bash scripts/ci_local.sh --require-mac   # adds the macOS stages over SSH
python3 scripts/check_localization.py
python3 scripts/check_docs.py
xcodegen generate --spec project.yml # only with XcodeGen 2.49.1; commit the regenerated project
bash scripts/setup_local_signing.sh <TEAM_ID>  # writes gitignored Config/Local.xcconfig
bash scripts/ci_screenshots.sh de|en|zh-Hans  # opt-in screenshot capture (macOS)
```

The optional `ci_local.sh` macOS stage requires an online Mac with Xcode and SSH access; on Linux
it is reported as SKIP. GitHub Actions (`ci-required`) is the authoritative gate for macOS work.
Pushes to `main` run the **fast** macOS tier (unit tests + UI smoke list); pull requests, the nightly
run and manual dispatches run the **full** tier (see [docs/testing.md](docs/testing.md#ci-test-tiers)).

## Non-negotiables

### Never commit secrets or local information

- No Apple Team IDs, certificates, provisioning profiles, internal hostnames, machine names,
  usernames or absolute home paths in tracked files, commits, issues, PRs, logs or screenshots.
- `Config/Local.xcconfig` is gitignored and must stay that way. Local signing is written by
  `scripts/setup_local_signing.sh` (or copied from `Config/Local.xcconfig.example`); never commit
  it or add `DEVELOPMENT_TEAM` to `project.yml` / `project.pbxproj`.
- CI uses the placeholder Team ID `TESTTEAM01` only inside `scripts/ci_device_checks.sh`, which
  backs up and restores any real local config. Do not reuse a real Team ID there.
- No secrets in test fixtures, logs or issue bodies. See [SECURITY.md](SECURITY.md).

### Architecture and time

- Put pure logic in `BrushCore` (no UIKit/SwiftUI). Keep views, audio, speech, haptics and time
  behind the protocols in `BrushCore`/`ToothBrushHero` (`AppClock`, `SpeechAnnouncing`,
  `AudioPlaying`, `HapticFeedback`, `ProgressStore`) so behaviour is testable with fakes.
- Session timing uses the injected **monotonic** clock (`AppClock.uptime`, based on
  `ProcessInfo.systemUptime`). Never use `Date()`/wall-clock arithmetic to measure elapsed brushing
  time. Calendar-day and day-part logic uses the injected `AppClock.now` and `Calendar`.
- Persist changes through the existing `ProgressStore` / tolerant `Codable` models. Keep old saves
  readable (missing fields default; corrupt payloads are backed up, not overwritten). Breaking a
  saved schema requires a migration and a MINOR version bump.
- Do not add network access, analytics, ads, tracking SDKs or third-party dependencies without an
  explicit issue decision; the app's promise is offline and account-free.

### Localization, accessibility and UI behaviour

- All user-facing copy goes through the String Catalog (`ToothBrushHero/Resources/Localizable.xcstrings`
  for UI/VoiceOver/TTS copy, `InfoPlist.xcstrings` for the app name). Add **English source +
  German + Simplified Chinese** for every new/changed key and run
  `python3 scripts/check_localization.py`. See [docs/localization.md](docs/localization.md).
- Keep existing German copy unchanged when refactoring unless the issue asks to change it. Avoid
  comma-separated string concatenation for sentences; use format strings or complete localized
  sentences.
- Keep accessibility identifiers stable — UI tests and screenshot tests depend on them. Put
  identifiers on leaf controls, not containers. Preserve VoiceOver labels/values, Dynamic Type
  (scalable styles), contrast (WCAG tests) and Reduce Motion behaviour.
- `ZP_UI_TEST_*` environment hooks are parsed only inside `#if DEBUG` in
  `ToothBrushHero/App/LaunchOptions.swift`; Release builds must ignore them. `ZP_UI_TEST_FAST=1`
  is the UI-test fast mode; keep at least one normal-animation smoke test.

### Project and build files

- `project.yml` is the source of truth for the Xcode project. After changing it (or adding/removing
  files under source paths), regenerate with XcodeGen 2.49.1 and commit
  `ToothBrushHero.xcodeproj`. Do not hand-edit the `.pbxproj`; `scripts/ci_xcodegen_drift.sh` and
  the local static checks fail on drift.
- Compiler warnings are errors (`SWIFT_TREAT_WARNINGS_AS_ERRORS`). `swift-format` lint is strict;
  run `scripts/format.sh` before committing.
- Do not weaken CI gates, coverage floors, privacy checks or test hooks to make a change pass.
  Fix the code/tests or raise the issue with evidence.

## Workflow: issue → branch → PR → CI → squash merge

1. **Issue first.** Bugs, features and non-trivial maintenance work need an issue (templates in
   `.github/ISSUE_TEMPLATE/`). Check existing issues and link the one you are solving. Do not
   close an issue until its acceptance criteria and this file's definition of done are met.
2. **Branch** from `main`: `type/number-slug`, for example `fix/42-timer-pause`,
   `docs/16-ai-agent-instructions`, `chore/19-release-0.2.0`. Types: `feat`, `fix`, `docs`, `test`,
   `refactor`, `perf`, `ci`, `chore`, `build`.
3. **Commit** with Conventional Commits: `<type>: <description>` (small focused commits are fine).
4. **Open a PR** using `.github/pull_request_template.md`; link the issue (`Closes #NN` when the
   PR fully completes it), state what changed, why, and how you tested it. Add screenshots for UI
   changes.
5. **CI:** wait for the `ci-required` aggregate check to be green (it requires `changes`,
   `core-tests`, `static-checks`, `ios-tests` and `ios-static-builds`; skipped macOS jobs count as
   success for docs-only changes, and `ios-static-builds` only runs in the full tier). Resolve review conversations. The `main-requires-pr-and-ci` and
   `protect-main` rulesets require a PR, resolved conversations, squash merge and the
   `ci-required` check; deletion and force-push of `main` are blocked. Do not bypass rules or push
   directly to `main` — even the maintainer's bypass is for trivial maintenance only, not for agent
   work.
6. **Squash-merge** (the only merge method). Delete the head branch after merge.

Merge PRs only when the latest run is green; a `cancelled` run is not a pass. Dependabot PRs follow
the same rule (they often rebase after each `main` push, which creates new runs). Release commits,
tags and GitHub Releases are cut by the maintainer using `scripts/bump_version.sh` and
`CHANGELOG.md`; do not bump versions or tag releases unless the issue explicitly asks.

## Definition of done

A change is done only when all applicable items hold:

- [ ] Behaviour change is covered by focused tests; existing tests were not weakened or skipped.
- [ ] `bash scripts/format.sh` / `bash scripts/lint.sh` clean, and `bash scripts/ci_static_checks.sh`
      passes.
- [ ] `bash scripts/ci_coverage_core.sh` passes (≥ 90 %); on macOS the iOS stages and app logic
      coverage (≥ 90 %) pass. If you cannot run Xcode locally, the PR's `ci-required` check is green.
- [ ] No new compiler warnings; no new secrets/local paths; `Config/Local.xcconfig`, `build/` and
      derived data are not tracked.
- [ ] Localization: new/changed copy exists in English, German and Simplified Chinese; catalog
      check passes. Accessibility identifiers and labels remain valid.
- [ ] If UI changed: screenshots/visual checks and the accessibility-size test still pass; note any
      manual device check needed in the PR.
- [ ] If `project.yml`/source list changed: committed Xcode project is regenerated and drift-free.
- [ ] Docs updated (`README.md`, `docs/`), and `CHANGELOG.md` `[Unreleased]` updated for
      user-facing or workflow-visible changes.
- [ ] PR linked to the issue, CI green, and issue acceptance criteria met with evidence (commands,
      CI run, device check).

## Don't

- Don't commit `Config/Local.xcconfig`, `.build/`, `build/`, DerivedData, `.xcresult`, screenshots
  produced by an uncommitted run, or any credentials.
- Don't push directly to `main`, force-push, rewrite published history or disable/circumvent CI.
- Don't hand-edit `ToothBrushHero.xcodeproj/project.pbxproj`; edit `project.yml` and regenerate.
- Don't edit the `.xcstrings` catalogs wholesale or reorder/rename existing keys when refactoring;
  Xcode may rewrite catalogs on build — discard unintended catalog changes with
  `git checkout -- ToothBrushHero/Resources`.
- Don't add sleeps to fix UI-test flakiness. Use `UITestCase` wait helpers / `waitForExistence`,
  investigate the cause, and follow [docs/testing.md](docs/testing.md).
- Don't add features or refactors outside the linked issue; keep PRs scoped.

## Troubleshooting

- **"Signing ... requires a development team":** write local signing settings with
  `bash scripts/setup_local_signing.sh <TEAM_ID>` (or copy `Config/Local.xcconfig.example`);
  verify `Config/Shared.xcconfig` includes `Local.xcconfig`. Never commit the file. On CI the
  placeholder path is checked by `scripts/ci_device_checks.sh`; see
  [docs/development.md](docs/development.md#troubleshooting).
- **XcodeGen drift:** install/use XcodeGen 2.49.1 and run `xcodegen generate --spec project.yml`;
  commit the generated project. The local static check and macOS CI run `scripts/ci_xcodegen_drift.sh`.
- **Simulator or UI-test flake:** capture the failing test/log, rerun once to check, and fix the
  root cause. Do not delete assertions or add fixed sleeps. Locally use `scripts/ci_ios_test.sh`;
  timing/flake policy is in [docs/testing.md](docs/testing.md).
- **Xcode 27 String Catalog errors:** symbol generation is deliberately disabled in `project.yml`
  (`STRING_CATALOG_GENERATE_SYMBOLS: NO`) because keys are natural-language strings and format
  strings. Do not re-enable it unless the catalog keys become valid Swift symbols.
- **Dependabot action updates:** review the version, merge when `ci-required` is green, or close
  with a comment if incompatible. The `swift:6.2-noble` container digest in `ci.yml` is updated
  manually (Dependabot cannot update `container:` images). The macOS jobs use the Xcode version in
  `.xcode-version` (`scripts/ci_select_xcode.sh`); change it deliberately, never to "latest".
- **Cannot run Xcode on Linux:** that is expected. Run `ci_local.sh --skip-mac`, push a branch and
  let GitHub Actions run the macOS job; do not report iOS tests as passed without a green run.

## Where to look

- [README.md](README.md) — features, setup, project structure
- [docs/architecture.md](docs/architecture.md) — module boundaries, session/reward/persistence model
- [docs/requirements.md](docs/requirements.md) — product scope and constraints
- [docs/development.md](docs/development.md) — setup, signing/device, commands, CI, releases
- [docs/testing.md](docs/testing.md) — test strategy, timing, flake policy, inventory, manual device checklist
- [docs/adr/](docs/adr/) — architecture decision records; [ROADMAP.md](ROADMAP.md) — themes and milestones
- [docs/localization.md](docs/localization.md) — String Catalog workflow
- [docs/privacy.md](docs/privacy.md), [SECURITY.md](SECURITY.md) — privacy/data and vulnerability reporting
- [CONTRIBUTING.md](CONTRIBUTING.md), [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md) — collaboration rules
- [CHANGELOG.md](CHANGELOG.md) — released and unreleased changes
