# CLAUDE.md

This file is a pointer for Claude Code. **The source of truth is [AGENTS.md](AGENTS.md)** — read it
before making any change. GitHub Copilot gets the same guidance from
[.github/copilot-instructions.md](.github/copilot-instructions.md).

## Quick orientation

- Tooth Brush Hero: offline, multilingual (English source, German, Simplified Chinese) iOS
  tooth-brushing timer for children. SwiftUI, iOS 17+; `BrushCore/` is a pure Swift package tested
  on Linux, `ToothBrushHero/` is the app. Xcode 16.4+, XcodeGen 2.49.1, Swift 6.2 for `BrushCore`.
- Read [AGENTS.md](AGENTS.md), then [docs/architecture.md](docs/architecture.md),
  [docs/development.md](docs/development.md) and [docs/testing.md](docs/testing.md) as needed.
- Manual checklist: [docs/testing.md](docs/testing.md#manual-device-checklist-iphone-12-pro-max). Copy workflow:
  [docs/localization.md](docs/localization.md). Contributing: [CONTRIBUTING.md](CONTRIBUTING.md).

## Commands to verify a change

```bash
bash scripts/format.sh && bash scripts/lint.sh   # swift-format (may rewrite sources)
bash scripts/ci_static_checks.sh                 # parse, lint, ShellCheck, docs, links, privacy, ...
bash scripts/ci_coverage_core.sh                 # BrushCore tests + >= 90 % line coverage
bash scripts/ci_local.sh --skip-mac              # core + static on Linux
```

macOS only (cannot run on Linux; use GitHub Actions if no Mac is available):

```bash
bash scripts/ci_ios_test.sh
bash scripts/ci_coverage_ios.sh                  # app logic floor >= 90 %
bash scripts/ci_release_checks.sh
bash scripts/ci_device_checks.sh
bash scripts/ci_analyze.sh
bash scripts/ci_xcodegen_drift.sh
```

## Hard rules (details in AGENTS.md)

- No Team IDs, certificates, internal hostnames, usernames or machine paths in tracked files,
  commits, issues, PRs, logs or screenshots. `Config/Local.xcconfig` stays gitignored; use
  `bash scripts/setup_local_signing.sh <TEAM_ID>` locally.
- Session timing uses the injected monotonic `AppClock.uptime`, never `Date()`.
- Pure logic belongs in `BrushCore`; inject services behind protocols
  (`AppClock`, `SpeechAnnouncing`, `AudioPlaying`, `HapticFeedback`, `ProgressStore`).
- User-facing copy goes through `ToothBrushHero/Resources/Localizable.xcstrings` (English source +
  German + Simplified Chinese); run `python3 scripts/check_localization.py`.
- Keep accessibility identifiers stable, `ZP_UI_TEST_*` hooks inside `#if DEBUG` in
  `LaunchOptions.swift`, and Release builds free of test hooks.
- Edit `project.yml` and regenerate with XcodeGen 2.49.1; never hand-edit the `.pbxproj`.
- Do not weaken tests, coverage floors, lint/warning gates or CI checks.

## Workflow

Issue → branch `type/number-slug` from `main` → Conventional Commit → PR (link the issue) →
`ci-required` green (docs-only changes skip macOS) → squash merge. Do not push directly to `main`
or force-push. Release version bumps/tags are maintainer-only (`scripts/bump_version.sh`).

Run the checks and record evidence before calling work done; follow the Definition of Done in
[AGENTS.md](AGENTS.md).
