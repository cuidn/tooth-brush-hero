# Contributing

Thanks for helping improve Tooth Brush Hero! This is a small SwiftUI/iOS project; focused issues and
small pull requests are welcome.

## Before you start

- Read [README](README.md), [architecture](docs/architecture.md) and [requirements](docs/requirements.md).
- For non-trivial changes, open an issue first so the approach can be discussed.
- Do not include Apple Team IDs, signing profiles, personal certificates, internal hostnames or
  other local/machine-specific information. Signing overrides belong in the gitignored
  `Config/Local.xcconfig` (copy `Config/Local.xcconfig.example`).
- Never include secrets or personal data in issues, logs or screenshots.

## Local development

```bash
bash scripts/setup_local_signing.sh <YOUR_APPLE_TEAM_ID>   # writes gitignored Config/Local.xcconfig
open ToothBrushHero.xcodeproj
```

Real-device signing, installation on an iPhone, and troubleshooting are covered in
[docs/development.md](docs/development.md). `Config/Local.xcconfig` is gitignored and must never be
committed; the script does not echo the Team ID.

If you change `project.yml`, regenerate the committed project with XcodeGen:

```bash
xcodegen generate --spec project.yml
```

Requirements: Xcode 16.4+, iOS 17 SDK/simulator; Swift 6.2 for `BrushCore` on Linux. XcodeGen 2.49+
is optional and only needed when project.yml changes.

## Checks before opening a PR

```bash
bash scripts/format.sh              # then bash scripts/lint.sh must be clean
swift test --package-path BrushCore
bash scripts/ci_local.sh            # core tests/coverage + static + localization checks
```

Compiler warnings fail the build (`SWIFT_TREAT_WARNINGS_AS_ERRORS`), and `scripts/*.sh` must pass
ShellCheck. See [docs/development.md](docs/development.md#formatting-lint-and-static-analysis).

On a Mac, also run the iOS stages (or let GitHub Actions run them on the PR):

```bash
bash scripts/ci_static_checks.sh
bash scripts/ci_ios_test.sh
bash scripts/ci_coverage_ios.sh
bash scripts/ci_release_checks.sh
bash scripts/ci_device_checks.sh   # placeholder Team ID resolution + generic/platform=iOS build
bash scripts/ci_analyze.sh         # xcodebuild analyze
bash scripts/ci_xcodegen_drift.sh  # project.yml vs ToothBrushHero.xcodeproj (XcodeGen 2.49.1)
```

All checks must pass:
- BrushCore tests and line coverage ≥ 90 %
- app unit tests, UI tests, app logic coverage ≥ 80 %
- localization catalog has English/German/Simplified Chinese values for every key
- XcodeGen project is in sync with `project.yml`
- privacy manifest and release-hook checks pass
- device build and signing-configuration checks pass (`ci_device_checks.sh`, macOS only)

## Code guidelines

- Put pure logic in `BrushCore` (no UIKit/SwiftUI); keep views/audio/speech behind protocols so
  orchestration can be tested with fakes.
- Timer/session logic uses the injected monotonic clock (`AppClock.uptime`), never `Date()`.
- Keep German UI copy unchanged when refactoring localization; update
  `Localizable.xcstrings` (see [docs/localization.md](docs/localization.md)) and run
  `python3 scripts/check_localization.py`.
- Keep accessibility identifiers stable (UI tests depend on them); put identifiers on leaf
  controls, not container views.
- Add focused tests for every bug fix/behavior change. Tests must not depend on the device clock or
  system language (use fakes / explicit `-AppleLanguages` in UI tests).
- New files must be added through the existing XcodeGen source paths and the project regenerated.

## Pull requests

- Keep PRs scoped to one issue/feature; describe what changed, why, and how you tested it.
- Include screenshots for UI changes when practical.
- Update docs (`README.md`, `docs/`) when user-facing behaviour, setup or tests change.
- By contributing you agree that your contributions are licensed under the MIT License.

## Reporting issues

Use the issue templates; include the app version, iOS version/device (or simulator), language and
steps to reproduce. Do not attach personal data. For security/privacy issues, avoid posting
secrets publicly and open a minimal issue asking for a private channel.
