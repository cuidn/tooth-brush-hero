# Contributing

Thanks for helping improve Tooth Brush Hero! This is a small SwiftUI/iOS project; focused issues and
small pull requests are welcome.

## Before you start

- Read [AGENTS.md](AGENTS.md) for project conventions, commands and workflow (also linked from
  [README](README.md)). Product context is in the [documentation index](docs/README.md),
  [architecture](docs/architecture.md) and [requirements](docs/requirements.md); decisions are
  recorded in [docs/adr](docs/adr/README.md).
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

## Workflow: issue → branch → pull request → squash merge

1. **Issue first** for bugs, features and any large change. Use the issue templates; small typo or
   docs fixes can go straight to a PR.
2. **Branch** from `main` as `type/number-slug`, e.g. `fix/42-timer-pause`, `feat/7-parent-insights`,
   `docs/17-restructure`, `chore/19-release-0.2.0`. Types: `feat`, `fix`, `docs`, `test`, `refactor`,
   `perf`, `ci`, `chore`.
3. **Commit** with [Conventional Commits](https://www.conventionalcommits.org/):
   `<type>: <description>` (for example `fix: keep the timer paused while a call is active`).
4. **Open a pull request** using the template; link the issue (`Closes #42`), describe how you
   tested it and add screenshots for UI changes.
5. **CI**: the `ci-required` check must be green (it aggregates the Linux and macOS jobs; docs-only
   changes skip the macOS job). Pull requests run the full test tier. Conversations must be resolved. Dependabot PRs follow the same rule.
6. **Squash-merge** (the only merge method). The head branch is deleted on merge.

`main` is protected by repository rulesets: force-pushes and deletion are blocked, and changes
arrive through pull requests with the `ci-required` check. The maintainer is the only person with
write access and may bypass the PR requirement for trivial maintenance; everyone else contributes
from a fork or branch via PR (first-time fork workflows need maintainer approval).

## Pull requests

- Keep PRs scoped to one issue/feature; describe what changed, why, and how you tested it.
- Include screenshots for UI changes when practical.
- Update docs (`README.md`, `docs/`) and `CHANGELOG.md` (`[Unreleased]`) when user-facing behaviour,
  setup or tests change.
- By contributing you agree that your contributions are licensed under the MIT License.

## Triage and releases

- New issues are triaged by the maintainer, who labels them (`bug`, `enhancement`, `maintenance`)
  and asks for missing information; issues without a reply for 30 days after such a request may be
  closed.
- Releases are cut by the maintainer: pre-1.0, features bump MINOR and fixes bump PATCH, tags are
  `vX.Y.Z`, and the GitHub Release notes come from `CHANGELOG.md`. The steps are in
  [docs/development.md](docs/development.md#releases-and-versioning).

## Reporting issues

Use the issue templates; include the app version, iOS version/device (or simulator), language and
steps to reproduce. Do not attach personal data.

## Security

Report vulnerabilities privately, as described in [SECURITY.md](SECURITY.md). Never post secrets or
personal data in public issues.
