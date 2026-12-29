# Roadmap

Themes and milestones for Tooth Brush Hero. This is the direction, not a promise: scope and order
change with feedback, and the source of truth for individual tasks is the
[issue tracker](https://github.com/cuidn/tooth-brush-hero/issues). Shipped changes are in
[CHANGELOG.md](CHANGELOG.md).

## Done: foundation (0.1.x)

- Public repository with CI, strict lint/warning/analysis gates, fast UI tests and a documented
  workflow (#12, #18, #19, #20), Swift 6 language mode and scripted versioning (#10), unlock
  thresholds defined once (#9).

## Next: 0.2.0, maintainability and habit building

| Theme | Why | Issues |
| --- | --- | --- |
| Code health | Smaller, previewable views and less coarse invalidation before more features land | #8 (split `AppModel`), #11 (typography tokens, shared components, previews) |
| Habit support | Children brush more reliably with a reminder and a clear next goal | #4 (local reminders), #5 (what coins are for, next goal) |
| Better guidance | Teach technique, not only timing | #6 (inner/outer/chewing surfaces, onboarding; shipped, copy review pending) |

## Later: 0.3.0, parents

| Theme | Why | Issues |
| --- | --- | --- |
| Parent insights | Parents and dentists want to see what happened over time | #7 (session history, weekly summary, export) |

## Toward 1.0.0

- First App Store release: privacy review of the manifest and listing text, real-device acceptance
  pass ([checklist](docs/testing.md#manual-device-checklist-iphone-12-pro-max)), refreshed
  screenshots in all three languages.
- Stable saved-data format with migrations for every schema change.

## Not planned

Accounts, analytics, advertising and network features. The app stays offline and private
(see [docs/privacy.md](docs/privacy.md)).
