# 0004: CI runs a fast tier on pushes and a full tier on pull requests and nightly

Status: Accepted

## Context

Every change used to run the whole macOS job: about 15 minutes per push on a free 3-core
`macos-15` runner. The UI tests were only about 18 % of that. The rest was compiling with coverage,
booting the simulator, the device-SDK build, `xcodebuild analyze` and the Release checks.

The goal was a shorter time from push to green. Two facts shape the options:

- The repository is public, so standard hosted runners cost nothing. Larger macOS runners exist only
  for organizations on a paid plan, not for a personal account (a GitHub Pro subscription does not
  change that), and they are billed per minute.
- A direct push to `main` is verified after the fact (the maintainer's admin bypass skips the pull
  request gate). Pull requests, mostly from agents, are the only place `ci-required` blocks a merge.

Earlier measurements ([testing.md](../testing.md#ci-runtime-experiments-12-what-did-not-help))
showed that a DerivedData cache, overlapping the simulator boot and parallel UI test workers do not
help on this runner.

## Decision

- **Two tiers**, selected by `ZP_TEST_TIER` in `scripts/ci_ios_test.sh` (default `full`, so local
  runs are unchanged):
  - `fast`, for every push to `main`: all unit tests and the UI smoke list in
    `scripts/ui_smoke_tests.txt` (three tests), plus the coverage floor.
  - `full`, for pull requests, the nightly run (03:17 UTC) and manual dispatch: every UI test, the
    device-SDK build, `xcodebuild analyze` and the Release checks.
- **Two parallel macOS jobs** in the full tier: `ios-tests` (simulator build and tests) and
  `ios-static-builds` (device build, analyze, Release checks). The tier is computed once in the
  `changes` job.
- **Stay on free hosted runners.** No paid runner, no self-hosted runner (arbitrary fork code on a
  personal machine), no Xcode Cloud until builds are shipped through TestFlight.
- **No automatic test retries.** The flake policy in [testing.md](../testing.md#flake-policy) stands:
  a flaky test gets a root-cause fix or a quarantine issue.
- **Pin the toolchain that can break CI.** The Xcode version lives in `.xcode-version` and is
  selected by `scripts/ci_select_xcode.sh`. The Swift container digest, XcodeGen and swift-format
  versions stay manual pins; only a removed Xcode breaks CI, and the nightly run reports it.
- **Nightly failures become an issue.** A failed scheduled run opens (or comments on) one
  `nightly-failure` issue through the `nightly-alert` job, the only job with `issues: write`.
- **No git hooks.** Failures on `main` are rare (about 1 in 40 runs once the pipeline settled).

## Consequences

- First measurements on `macos-15` (one run each; runner variance is 2-5x per phase): a push took
  about 500-650 s and a full run 602-978 s, against about 900-970 s before. Details and the per-job
  breakdown are in [testing.md](../testing.md#fast-vs-full-tier-on-github).
- A UI regression outside the smoke list can sit on `main` until the nightly or a manual `full`
  run. Mitigations: run `bash scripts/ci_ios_test.sh` locally after changing views, and dispatch the
  CI workflow with `tier: full` before a release.
- The smoke list must stay valid: `scripts/check_ui_smoke_tests.py` fails the static checks when a
  listed test is renamed or removed, so the fast tier cannot silently shrink.
- About 260 s of simulator boot and compile remain in both tiers. That is the floor on this runner.
- Both macOS jobs use a runner each, so a pull request waits for two queue slots instead of one.
  Queue time was about 20 s when measured.

## Alternatives considered

- **Paid larger runner** (`macos-15-xlarge`): needs an organization on a paid plan and is billed per
  minute; the speed-up from 5 instead of 3 cores was never measured here.
- **Self-hosted runner on the maintainer's Mac:** fastest and free, but unsafe on a public repository
  unless restricted, and it competes with development work.
- **Xcode Cloud, Bitrise, Codemagic, Cirrus:** replace the runner or the service, not `xcodebuild`
  or the simulator, so they would not remove the cost that dominates the run.
- **fastlane, Tuist, Bazel:** no signing or distribution yet (fastlane), and no multi-module build
  large enough to need caching or hermetic builds (Tuist, Bazel).
- **Choosing the tier by changed paths on pull requests:** most agent changes touch
  `ToothBrushHero/**`, so the saving would be small; pull requests keep the full tier.
- **Sharding the UI tests across runners:** each shard repeats about 300 s of boot and build.
- **Automatic retries, pre-push hooks, a toolchain-freshness job:** the observed flake rate and
  failure rate do not justify them (see the decision above).

## Revisit when

- Shipping through TestFlight or the App Store starts: add fastlane or Xcode Cloud as a separate
  release pipeline.
- The fast tier is repeatedly slower than about 10 minutes across several runs, or the full tier
  than about 15: re-measure before changing the smoke list or the runner.
- UI flakes appear in the fast or full tier: reconsider retries only after a root-cause attempt.
- The repository moves into an organization: a larger runner becomes available and worth measuring.
