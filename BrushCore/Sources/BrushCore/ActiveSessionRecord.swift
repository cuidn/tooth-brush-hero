import Foundation

/// A lightweight record of a brushing session in progress, persisted with
/// `AppProgress` so a session survives an app kill or background termination
/// (#8).
///
/// It stores the schedule (mode + zone durations, including UI-test
/// shortened schedules), how much brushing time had been completed
/// (excluding pauses) and when it was saved. The monotonic timer cannot be
/// reconstructed across launches, so a restored session always starts
/// **paused** at `elapsed`; the wall clock (`savedAt`) is used only to expire
/// stale records.
public struct ActiveSessionRecord: Codable, Equatable, Sendable {
    /// Sessions older than two hours are discarded instead of offered for
    /// continuation (two hours is long enough for a phone call or a sibling
    /// interruption, short enough to avoid a stale prompt the next evening).
    public static let restoreWindow: TimeInterval = 2 * 60 * 60
    /// Small tolerance for a clock that was moved slightly backwards.
    public static let futureSkewTolerance: TimeInterval = 5 * 60

    public var schedule: BrushSchedule
    /// Brushing time completed so far (pauses excluded, 0 < elapsed < total).
    public var elapsed: TimeInterval
    /// Wall-clock instant when the record was written.
    public var savedAt: Date

    public init(schedule: BrushSchedule, elapsed: TimeInterval, savedAt: Date) {
        self.schedule = schedule
        self.elapsed = elapsed
        self.savedAt = savedAt
    }

    /// Whether this record may be offered as "Weiterputzen?" at `now`.
    ///
    /// Invalid schedules/elapsed values and records older than
    /// `restoreWindow` (or implausibly far in the future) are rejected.
    public func isRestorable(at now: Date) -> Bool {
        let total = schedule.totalDuration
        guard elapsed.isFinite, elapsed > 0, total.isFinite, elapsed < total else { return false }
        guard savedAt.timeIntervalSinceReferenceDate.isFinite else { return false }
        let age = now.timeIntervalSince(savedAt)
        return age >= -Self.futureSkewTolerance && age <= Self.restoreWindow
    }

    /// Builds the paused `BrushSession` for this record at monotonic time
    /// `now` (`AppClock.uptime`). Returns `nil` when the record is invalid.
    public func makeSession(now: TimeInterval) -> BrushSession? {
        BrushSession(schedule: schedule, restoringElapsed: elapsed, now: now)
    }
}
