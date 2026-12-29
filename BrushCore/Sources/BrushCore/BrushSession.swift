import Foundation

public enum SessionState: String, Equatable, Sendable {
    case running
    case paused
    case finished
}

/// A value type snapshot of the session at a given point in time.
/// The UI only needs this snapshot to render the whole session screen.
public struct SessionSnapshot: Equatable, Sendable {
    public let state: SessionState
    public let elapsed: TimeInterval
    public let remaining: TimeInterval
    public let total: TimeInterval
    /// Overall progress from 0 to 1.
    public let progress: Double
    public let zoneIndex: Int
    public let zoneCount: Int
    public let zone: BrushZone
    /// Remaining seconds inside the current zone.
    public let zoneRemaining: TimeInterval
    /// Progress of the current zone from 0 to 1.
    public let zoneProgress: Double
    /// Index of the current step inside the zone's surfaces (#6).
    public let surfaceIndex: Int

    /// Number of surface steps in the current zone (3 for side areas, 2 for the front).
    public var surfaceCount: Int { zone.id.surfaces.count }

    /// The surface to brush right now (outer, inner or chewing).
    public var surface: BrushSurface { zone.id.surfaces[surfaceIndex] }

    public init(
        state: SessionState,
        elapsed: TimeInterval,
        remaining: TimeInterval,
        total: TimeInterval,
        progress: Double,
        zoneIndex: Int,
        zoneCount: Int,
        zone: BrushZone,
        zoneRemaining: TimeInterval,
        zoneProgress: Double,
        surfaceIndex: Int = 0
    ) {
        self.state = state
        self.elapsed = elapsed
        self.remaining = remaining
        self.total = total
        self.progress = progress
        self.zoneIndex = zoneIndex
        self.zoneCount = zoneCount
        self.zone = zone
        self.zoneRemaining = zoneRemaining
        self.zoneProgress = zoneProgress
        self.surfaceIndex = min(max(0, surfaceIndex), zone.id.surfaces.count - 1)
    }
}

/// The brushing session state machine.
///
/// Time is an injected **monotonic** value (seconds, e.g. from
/// `ProcessInfo.processInfo.systemUptime`), never the wall clock: changing
/// the system time, DST or the time zone cannot finish or stretch a session
/// (#14). The calendar day for rewards is decided separately by
/// `RewardEngine` from the wall-clock date at completion.
///
/// The session never accumulates ticks itself, which makes it immune to
/// dropped frames, backgrounding and clock jitter, and easy to unit test.
public struct BrushSession: Equatable, Sendable {
    public let schedule: BrushSchedule
    /// Monotonic reference time when the session started.
    public let startedAt: TimeInterval
    public private(set) var state: SessionState

    /// Total time spent paused so far.
    private var pausedTotal: TimeInterval
    /// Start of the current pause, if paused.
    private var pauseStartedAt: TimeInterval?

    public init(schedule: BrushSchedule, now: TimeInterval) {
        self.schedule = schedule
        self.startedAt = now
        self.state = .running
        self.pausedTotal = 0
        self.pauseStartedAt = nil
    }

    /// Restores a session that was paused when the app was terminated (#8).
    ///
    /// The returned session starts in `.paused` at `restoringElapsed`, so the
    /// child explicitly confirms "Weiterputzen" before time runs again. Time
    /// before the restore is never counted twice: `startedAt` is shifted back
    /// by the restored elapsed time and the first resume only adds the pause
    /// duration after the restore. Returns `nil` for invalid values (0, at or
    /// beyond the total duration, non-finite) so callers fall back to a fresh
    /// session instead of awarding an instant completion.
    public init?(
        schedule: BrushSchedule,
        restoringElapsed elapsed: TimeInterval,
        now: TimeInterval
    ) {
        let total = schedule.totalDuration
        guard elapsed.isFinite, elapsed > 0, total.isFinite, elapsed < total else { return nil }
        self.schedule = schedule
        self.startedAt = now - elapsed
        self.state = .paused
        self.pausedTotal = 0
        self.pauseStartedAt = now
    }

    /// Freezes the timer. No-op unless the session is running.
    public mutating func pause(now: TimeInterval) {
        guard state == .running else { return }
        state = .paused
        pauseStartedAt = now
    }

    /// Continues a paused session. No-op unless the session is paused.
    public mutating func resume(now: TimeInterval) {
        guard state == .paused, let pauseStart = pauseStartedAt else { return }
        pausedTotal += max(0, now - pauseStart)
        pauseStartedAt = nil
        state = .running
    }

    /// Brushing time consumed, excluding pauses, clamped to `0...totalDuration`.
    public func elapsed(at now: TimeInterval) -> TimeInterval {
        let reference: TimeInterval
        switch state {
        case .paused:
            reference = pauseStartedAt ?? now
        case .running, .finished:
            reference = now
        }
        let raw = reference - startedAt - pausedTotal
        return min(schedule.totalDuration, max(0, raw))
    }

    /// Remaining brushing time.
    public func remaining(at now: TimeInterval) -> TimeInterval {
        max(0, schedule.totalDuration - elapsed(at: now))
    }

    /// A complete, render-ready view of the session at `now`.
    public func snapshot(at now: TimeInterval) -> SessionSnapshot {
        let elapsed = elapsed(at: now)
        let total = schedule.totalDuration
        let zoneIndex = schedule.zoneIndex(at: elapsed)
        let zone = schedule.zones[zoneIndex]
        let zoneStart = schedule.startTime(ofZoneAt: zoneIndex)
        let zoneElapsed = min(zone.duration, max(0, elapsed - zoneStart))
        let effectiveState: SessionState
        if state == .finished || elapsed >= total {
            effectiveState = .finished
        } else {
            effectiveState = state
        }
        return SessionSnapshot(
            state: effectiveState,
            elapsed: elapsed,
            remaining: max(0, total - elapsed),
            total: total,
            progress: total > 0 ? min(1, max(0, elapsed / total)) : 1,
            zoneIndex: zoneIndex,
            zoneCount: schedule.count,
            zone: zone,
            zoneRemaining: max(0, zone.duration - zoneElapsed),
            zoneProgress: zone.duration > 0 ? min(1, max(0, zoneElapsed / zone.duration)) : 1,
            surfaceIndex: zone.surfaceIndex(atZoneElapsed: zoneElapsed)
        )
    }

    /// Marks the session as finished when the schedule's total duration has
    /// been reached. Returns `true` only on the transition, so callers can
    /// safely use it to fire the completion logic exactly once.
    @discardableResult
    public mutating func finishIfDue(at now: TimeInterval) -> Bool {
        guard state != .finished else { return false }
        let elapsedNow = elapsed(at: now)
        guard elapsedNow >= schedule.totalDuration else { return false }
        state = .finished
        pauseStartedAt = nil
        return true
    }
}
