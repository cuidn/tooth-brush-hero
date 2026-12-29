import Foundation

/// Throttles attempts at the parent gate (#21).
///
/// The state is persisted with `AppProgress` so killing and relaunching the
/// app does not reset the counter or lift a lockout. The clock is injected
/// (`now: Date`) so the state machine can be unit tested deterministically.
///
/// Rules:
/// - failures 1 and 2: no lockout
/// - failure 3: lock for 30 s
/// - failure 4: lock for 60 s
/// - failure 5 and later: lock for 300 s
/// - a correct answer clears failures and any lockout
public struct ParentGateGuard: Codable, Equatable, Sendable {
    public static let failuresBeforeFirstLock = 3
    /// Lockout durations for failures 3, 4 and 5+.
    public static let lockDurations: [TimeInterval] = [30, 60, 300]

    public var failedAttempts: Int
    public var lockedUntil: Date?

    public init(failedAttempts: Int = 0, lockedUntil: Date? = nil) {
        self.failedAttempts = max(0, failedAttempts)
        self.lockedUntil = lockedUntil
    }

    private enum CodingKeys: String, CodingKey {
        case failedAttempts
        case lockedUntil
    }

    /// Tolerant decoding: a missing field means "no failures / not locked".
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.failedAttempts = max(0, (try? container.decodeIfPresent(Int.self, forKey: .failedAttempts)) ?? 0)
        self.lockedUntil = try? container.decodeIfPresent(Date.self, forKey: .lockedUntil)
    }

    /// Registers a wrong answer at `now` and returns the lockout duration that
    /// applies (0 when the attempt is still allowed to retry immediately).
    @discardableResult
    public mutating func registerFailure(at now: Date) -> TimeInterval {
        failedAttempts += 1
        let lock = Self.lockDuration(forFailureCount: failedAttempts)
        if lock > 0 {
            lockedUntil = now.addingTimeInterval(lock)
        }
        return lock
    }

    /// Seconds until the current lockout expires (0 when not locked).
    public func remainingLockout(at now: Date) -> TimeInterval {
        guard let lockedUntil else { return 0 }
        return max(0, lockedUntil.timeIntervalSince(now))
    }

    public func isLocked(at now: Date) -> Bool {
        remainingLockout(at: now) > 0
    }

    /// Clears the failure counter and any lockout after a correct answer.
    public mutating func registerSuccess() {
        failedAttempts = 0
        lockedUntil = nil
    }

    static func lockDuration(forFailureCount count: Int) -> TimeInterval {
        switch count {
        case ..<Self.failuresBeforeFirstLock:
            return 0
        case Self.failuresBeforeFirstLock:
            return Self.lockDurations[0]
        case Self.failuresBeforeFirstLock + 1:
            return Self.lockDurations[1]
        default:
            return Self.lockDurations[2]
        }
    }
}
