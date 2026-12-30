# Documentation index

All documentation is in English. The app itself is localized (English, German, Simplified Chinese).

## Start here

| Document | Read it to |
| --- | --- |
| [../README.md](../README.md) | See what the app does, build it and run it |
| [../CONTRIBUTING.md](../CONTRIBUTING.md) | Contribute: issue → branch → PR → CI → squash merge |
| [../AGENTS.md](../AGENTS.md) | Work as an AI coding agent (also [CLAUDE.md](../CLAUDE.md) and [Copilot instructions](../.github/copilot-instructions.md)) |
| [../SECURITY.md](../SECURITY.md) | Report a vulnerability privately |

## Reference

| Document | Contents |
| --- | --- |
| [architecture.md](architecture.md) | Modules, session/reward/persistence model, app layer, CI architecture |
| [requirements.md](requirements.md) | Product scope, constraints and behaviour requirements |
| [development.md](development.md) | Setup, signing and real-device install, commands, CI, repository protection, releases, troubleshooting |
| [testing.md](testing.md) | Test strategy, fast mode, timings, flake policy, test inventory, manual device checklist |
| [localization.md](localization.md) | String Catalog workflow, TTS and VoiceOver notes |
| [privacy.md](privacy.md) | What is stored on the device and what is not |

## Decisions and plans

| Document | Contents |
| --- | --- |
| [adr/](adr/) | Architecture decision records ([0001](adr/0001-monotonic-session-timer.md), [0002](adr/0002-local-signing-xcconfig.md), [0003](adr/0003-string-catalog-localization.md), [0004](adr/0004-ci-test-tiers.md)) |
| [../ROADMAP.md](../ROADMAP.md) | Themes and milestones, linked to issues |
| [../CHANGELOG.md](../CHANGELOG.md) | What changed in each release |

## Screenshots

[screenshots/](screenshots/) holds the images used in the README. They show the German UI unless
they were refreshed later; regenerate them with the **Screenshots** workflow or
`scripts/ci_screenshots.sh` (see [development.md](development.md#regenerating-screenshots)).

## Conventions

- Run `python3 scripts/check_docs.py` (part of `scripts/ci_static_checks.sh`): it fails on broken
  relative links, missing required files, documents missing from this index and references to
  removed paths.
- Record significant technical decisions as a new ADR (`docs/adr/NNNN-title.md`, status
  Proposed/Accepted/Superseded) instead of rewriting history; link it from this index.
- Update `CHANGELOG.md` under `[Unreleased]` for user-visible changes.
