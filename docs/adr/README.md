# Architecture decision records

Short records of significant decisions: context, the decision, and its consequences. Add a new
file `NNNN-short-title.md` for each decision; never rewrite an accepted one, supersede it instead.

| ADR | Status | Decision |
| --- | --- | --- |
| [0001](0001-monotonic-session-timer.md) | Accepted | Session timing uses an injected monotonic clock |
| [0002](0002-local-signing-xcconfig.md) | Accepted | Signing settings live in a gitignored local xcconfig |
| [0003](0003-string-catalog-localization.md) | Accepted | Localization uses String Catalogs with English keys |
| [0004](0004-ci-test-tiers.md) | Accepted | CI runs a fast tier on pushes and a full tier on pull requests and nightly |
