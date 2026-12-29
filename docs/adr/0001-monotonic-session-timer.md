# 0001: Session timing uses an injected monotonic clock

Status: Accepted

## Context

A brushing session lasts two or three minutes and must neither finish early nor stretch when the
user (or the system) changes the date, timezone or daylight-saving offset. The wall clock
(`Date()`) can jump in both directions, and tests that depend on it are slow and flaky.

## Decision

`BrushSession` in `BrushCore` is a value-type state machine driven by a `TimeInterval` supplied by
the caller. The app injects `AppClock.uptime` (based on `ProcessInfo.systemUptime`), which is
monotonic and keeps counting while the app is backgrounded. Session logic never calls `Date()`.
Calendar concepts (streaks, daily cap, morning/evening slot) use a separate, injected calendar and
date, so the two concerns cannot interfere.

## Consequences

- Changing the system time cannot finish or stretch a session; tests use a fake clock and run in
  milliseconds on Linux.
- A restored session starts paused at the saved elapsed time (uptime resets on reboot), and the
  UI renders only `SessionSnapshot` values.
- Contributors must not introduce `Date()` into timer code (see [CONTRIBUTING.md](../../CONTRIBUTING.md)).

See [architecture.md](../architecture.md#schedule-and-session).
