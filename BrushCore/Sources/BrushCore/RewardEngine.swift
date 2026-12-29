import Foundation

/// All collectible stickers / badges of the app.
///
/// Titles and symbols are part of the app target so the core stays
/// language agnostic.
public enum BadgeID: String, Codable, CaseIterable, Sendable {
    case ersteBuerste
    case fleissigerPutzer
    case doppelPutzer
    case dreiTage
    case siebenTage
    case vierzehnTage
    case zehnPutzer
    case dreissigPutzer

    /// Whether the requirement for this badge is met by `state`.
    /// Already unlocked badges are never revoked (checked by the engine).
    public func requirementMet(by state: RewardState) -> Bool {
        switch self {
        case .ersteBuerste:
            state.completedSessions >= 1
        case .fleissigerPutzer:
            state.completedSessions >= 5
        case .doppelPutzer:
            state.sessionsByDay.values.contains { $0 >= 2 }
        case .dreiTage:
            state.bestStreak >= 3
        case .siebenTage:
            state.bestStreak >= 7
        case .vierzehnTage:
            state.bestStreak >= 14
        case .zehnPutzer:
            state.completedSessions >= 10
        case .dreissigPutzer:
            state.completedSessions >= 30
        }
    }
}

/// Morning / evening slot of a brushing day (#3). The local time decides the
/// part: before 14:00 is morning, from 14:00 on is evening.
public enum DayPart: String, Codable, CaseIterable, Sendable {
    case morning
    case evening
}

/// The persisted reward progress of the child.
public struct RewardState: Codable, Equatable, Sendable {
    public var coins: Int
    public var completedSessions: Int
    public var currentStreak: Int
    public var bestStreak: Int
    public var lastCompletedDay: DayKey?
    public var completedDays: Set<DayKey>
    public var sessionsByDay: [DayKey: Int]
    public var unlockedBadges: Set<BadgeID>
    /// Days with a rewarded morning session (local time before 14:00, #3).
    public var morningDays: Set<DayKey>
    /// Days with a rewarded evening session (local time from 14:00 on, #3).
    public var eveningDays: Set<DayKey>
    /// Monday of the week in which the one weekly streak forgiveness was
    /// consumed (#6); nil while the current week's freeze is still available.
    public var lastFreezeWeek: DayKey?

    public init(
        coins: Int = 0,
        completedSessions: Int = 0,
        currentStreak: Int = 0,
        bestStreak: Int = 0,
        lastCompletedDay: DayKey? = nil,
        completedDays: Set<DayKey> = [],
        sessionsByDay: [DayKey: Int] = [:],
        unlockedBadges: Set<BadgeID> = [],
        morningDays: Set<DayKey> = [],
        eveningDays: Set<DayKey> = [],
        lastFreezeWeek: DayKey? = nil
    ) {
        self.coins = coins
        self.completedSessions = completedSessions
        self.currentStreak = currentStreak
        self.bestStreak = bestStreak
        self.lastCompletedDay = lastCompletedDay
        self.completedDays = completedDays
        self.sessionsByDay = sessionsByDay
        self.unlockedBadges = unlockedBadges
        self.morningDays = morningDays
        self.eveningDays = eveningDays
        self.lastFreezeWeek = lastFreezeWeek
    }

    private enum CodingKeys: String, CodingKey {
        case coins
        case completedSessions
        case currentStreak
        case bestStreak
        case lastCompletedDay
        case completedDays
        case sessionsByDay
        case unlockedBadges
        case morningDays
        case eveningDays
        case lastFreezeWeek
    }

    /// Tolerant decoding (#13): every field has a default so adding new
    /// fields (or reading older/newer saves) never invalidates the whole
    /// reward state. A wrong JSON type still throws so the store can back
    /// up the payload. `encode(to:)` is synthesised.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.coins = try container.decodeIfPresent(Int.self, forKey: .coins) ?? 0
        self.completedSessions = try container.decodeIfPresent(Int.self, forKey: .completedSessions) ?? 0
        self.currentStreak = try container.decodeIfPresent(Int.self, forKey: .currentStreak) ?? 0
        self.bestStreak = try container.decodeIfPresent(Int.self, forKey: .bestStreak) ?? 0
        self.lastCompletedDay = try container.decodeIfPresent(DayKey.self, forKey: .lastCompletedDay)
        self.completedDays = try container.decodeIfPresent(Set<DayKey>.self, forKey: .completedDays) ?? []
        self.sessionsByDay = try container.decodeIfPresent([DayKey: Int].self, forKey: .sessionsByDay) ?? [:]
        self.unlockedBadges = try container.decodeIfPresent(Set<BadgeID>.self, forKey: .unlockedBadges) ?? []
        self.lastFreezeWeek = try container.decodeIfPresent(DayKey.self, forKey: .lastFreezeWeek)

        // Migration to the morning/evening model (#3): v1.0-v1.8 saves only
        // stored the number of sessions per day, not their time of day. Two
        // or more sessions count as both slots, a single session is assumed
        // to be the morning routine (documented approximation). Streaks,
        // coins and badges are kept untouched.
        if container.contains(.morningDays), container.contains(.eveningDays) {
            self.morningDays = try container.decodeIfPresent(Set<DayKey>.self, forKey: .morningDays) ?? []
            self.eveningDays = try container.decodeIfPresent(Set<DayKey>.self, forKey: .eveningDays) ?? []
        } else {
            var morning: Set<DayKey> = []
            var evening: Set<DayKey> = []
            let days = Set(self.sessionsByDay.keys).union(self.completedDays)
            for day in days {
                if (self.sessionsByDay[day] ?? 0) >= 2 {
                    morning.insert(day)
                    evening.insert(day)
                } else {
                    morning.insert(day)
                }
            }
            self.morningDays = morning
            self.eveningDays = evening
        }
    }
}

/// The result of one completed brushing session, used by the celebration UI.
public struct CompletionReward: Equatable, Sendable {
    public let coinsEarned: Int
    public let totalCoins: Int
    public let currentStreak: Int
    public let bestStreak: Int
    public let newBadges: [BadgeID]
    public let daySessions: Int
    public let isFirstToday: Bool
    /// True when the daily reward cap (2 sessions) was already reached: this
    /// session gave no coins, no badge progress and no streak change (#2).
    public let isRewardCapped: Bool
    /// Morning or evening slot of this completion (#3).
    public let dayPart: DayPart
    /// True when a missed day was forgiven by the weekly freeze (#6).
    public let isStreakForgiven: Bool
    /// True when the streak restarted because one or more days were missed
    /// and no freeze was available (#6); the celebration shows the best
    /// streak as encouragement.
    public let streakWasReset: Bool

    public init(
        coinsEarned: Int,
        totalCoins: Int,
        currentStreak: Int,
        bestStreak: Int,
        newBadges: [BadgeID],
        daySessions: Int,
        isFirstToday: Bool,
        isRewardCapped: Bool = false,
        dayPart: DayPart = .morning,
        isStreakForgiven: Bool = false,
        streakWasReset: Bool = false
    ) {
        self.coinsEarned = coinsEarned
        self.totalCoins = totalCoins
        self.currentStreak = currentStreak
        self.bestStreak = bestStreak
        self.newBadges = newBadges
        self.daySessions = daySessions
        self.isFirstToday = isFirstToday
        self.isRewardCapped = isRewardCapped
        self.dayPart = dayPart
        self.isStreakForgiven = isStreakForgiven
        self.streakWasReset = streakWasReset
    }
}

/// Pure reward rules: coins, streaks and sticker unlocks.
public enum RewardEngine {
    public static let coinsPerSession = 1
    /// At most two rewarded sessions per local day (#2). Further sessions are
    /// allowed and celebrated, but give no coins, badge progress or streak
    /// change.
    public static let maxRewardedSessionsPerDay = 2
    /// Local hour at which the evening slot starts (#3).
    public static let eveningStartHour = 14

    /// Morning before 14:00 local time, evening from 14:00 on (#3).
    public static func dayPart(
        of date: Date,
        calendar: Calendar = .current
    ) -> DayPart {
        let hour = calendar.component(.hour, from: date)
        return hour < eveningStartHour ? .morning : .evening
    }

    /// Whether the given day has a rewarded session in the given slot (#3).
    public static func isSlotDone(
        _ part: DayPart,
        on day: DayKey,
        state: RewardState
    ) -> Bool {
        switch part {
        case .morning: state.morningDays.contains(day)
        case .evening: state.eveningDays.contains(day)
        }
    }

    /// Whether the one weekly streak forgiveness for the week of `day` is
    /// still available (#6). Monday starts a new week.
    public static func canUseFreeze(for day: DayKey, state: RewardState) -> Bool {
        guard let last = state.lastFreezeWeek else { return true }
        return last != day.weekStartMonday
    }

    /// Records a completed session at `date` and returns what the child
    /// earned.
    ///
    /// Reward cap (#2), based on the local calendar day of `date`:
    /// - sessions 1 and 2 of a day are rewarded normally (+1 coin, counters,
    ///   slots, streak);
    /// - session 3 and later of the same day is **capped**: `coinsEarned` is
    ///   0 and no counter, slot, badge or streak changes.
    ///
    /// Streak rules (based on local calendar days):
    /// - first completion ever: streak = 1
    /// - same day again: streak unchanged
    /// - exactly the next day: streak += 1
    /// - exactly one day missed (gap of 2) and this week's "Waffenstillstand"
    ///   is still available: the missed day is forgiven, streak += 1 and the
    ///   freeze is consumed for the week of the completion day (#6);
    /// - any other gap (or a gap of 2 when this week's freeze is gone):
    ///   streak resets to 1, `bestStreak` is kept and `streakWasReset` is set;
    /// - a completion date before `lastCompletedDay` (clock turned back):
    ///   streak and `lastCompletedDay` are left untouched, everything else is
    ///   counted normally.
    @discardableResult
    public static func recordCompletion(
        state: inout RewardState,
        at date: Date,
        calendar: Calendar = .current
    ) -> CompletionReward {
        let day = DayKey(date: date, calendar: calendar)
        let part = dayPart(of: date, calendar: calendar)
        let previousSessionsToday = state.sessionsByDay[day] ?? 0
        let isFirstToday = previousSessionsToday == 0

        // Daily reward cap (#2): allow the session to finish and celebrate,
        // but do not touch any counter once the day already has 2 rewarded
        // sessions.
        guard previousSessionsToday < maxRewardedSessionsPerDay else {
            return CompletionReward(
                coinsEarned: 0,
                totalCoins: state.coins,
                currentStreak: state.currentStreak,
                bestStreak: state.bestStreak,
                newBadges: [],
                daySessions: previousSessionsToday,
                isFirstToday: false,
                isRewardCapped: true,
                dayPart: part
            )
        }

        state.coins += coinsPerSession
        state.completedSessions += 1
        state.completedDays.insert(day)
        state.sessionsByDay[day, default: 0] += 1
        switch part {
        case .morning: state.morningDays.insert(day)
        case .evening: state.eveningDays.insert(day)
        }

        var isStreakForgiven = false
        var streakWasReset = false
        if let last = state.lastCompletedDay {
            let delta = last.days(until: day)
            if delta == 1 {
                state.currentStreak += 1
                state.lastCompletedDay = day
            } else if delta == 2, canUseFreeze(for: day, state: state) {
                // One missed day is forgiven once per Monday-based week (#6).
                state.lastFreezeWeek = day.weekStartMonday
                state.currentStreak += 1
                state.lastCompletedDay = day
                isStreakForgiven = true
            } else if delta > 1 {
                state.currentStreak = 1
                state.lastCompletedDay = day
                streakWasReset = true
            }
            // delta == 0: second session today, streak unchanged.
            // delta < 0: completion in the past, keep the streak as is.
        } else {
            state.currentStreak = 1
            state.lastCompletedDay = day
        }
        state.bestStreak = max(state.bestStreak, state.currentStreak)

        let newBadges = BadgeID.allCases.filter { badge in
            !state.unlockedBadges.contains(badge) && badge.requirementMet(by: state)
        }
        state.unlockedBadges.formUnion(newBadges)

        return CompletionReward(
            coinsEarned: coinsPerSession,
            totalCoins: state.coins,
            currentStreak: state.currentStreak,
            bestStreak: state.bestStreak,
            newBadges: newBadges,
            daySessions: state.sessionsByDay[day] ?? 0,
            isFirstToday: isFirstToday,
            isRewardCapped: false,
            dayPart: part,
            isStreakForgiven: isStreakForgiven,
            streakWasReset: streakWasReset
        )
    }

    /// The streak that should be shown on the home screen: a streak stays
    /// alive through the current day even if the child has not brushed yet,
    /// but it is shown as 0 once a full day was missed.
    public static func activeStreak(
        of state: RewardState,
        at date: Date,
        calendar: Calendar = .current
    ) -> Int {
        guard let last = state.lastCompletedDay else { return 0 }
        let today = DayKey(date: date, calendar: calendar)
        let delta = last.days(until: today)
        // delta == 0: completed today, delta == 1: completed yesterday.
        // delta < 0 can only happen when the clock was turned back; keep the
        // displayed streak instead of punishing the child for a clock change.
        if delta <= 1 { return state.currentStreak }
        // One missed day is still alive until the end of today when this
        // week's forgiveness is available (#6). The freeze is only consumed
        // when the child actually completes a session.
        if delta == 2, canUseFreeze(for: today, state: state) {
            return state.currentStreak
        }
        return 0
    }

    // MARK: - Convenience queries used by the rewards screen

    /// Number of sessions completed on the local day of `date`.
    public static func sessions(
        on date: Date,
        state: RewardState,
        calendar: Calendar = .current
    ) -> Int {
        state.sessionsByDay[DayKey(date: date, calendar: calendar)] ?? 0
    }

    /// The last `count` local days ending with `date` (today last).
    public static func recentDays(
        endingAt date: Date,
        count: Int,
        calendar: Calendar = .current
    ) -> [(day: DayKey, date: Date)] {
        guard count > 0 else { return [] }
        return (0..<count).reversed().compactMap { offset in
            guard let dayDate = calendar.date(byAdding: .day, value: -offset, to: date) else {
                return nil
            }
            return (DayKey(date: dayDate, calendar: calendar), dayDate)
        }
    }
}
