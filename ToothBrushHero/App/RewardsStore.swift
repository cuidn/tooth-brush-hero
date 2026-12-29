import BrushCore
import Foundation
import Observation

/// Rewards and streak state (#8). Derived day values read `AppDateContext` so
/// midnight/time-zone refreshes still update the UI. Every mutator ends in the
/// repository's single `persist()`.
@MainActor
@Observable
final class RewardsStore {
    @ObservationIgnored private let repository: ProgressRepository
    @ObservationIgnored private let dateContext: AppDateContext
    @ObservationIgnored private let clock: AppClock

    init(repository: ProgressRepository, dateContext: AppDateContext, clock: AppClock) {
        self.repository = repository
        self.dateContext = dateContext
        self.clock = clock
    }

    var state: RewardState { repository.rewards }

    var coins: Int { repository.rewards.coins }

    var activeStreak: Int {
        _ = dateContext.dayRevision
        return RewardEngine.activeStreak(
            of: repository.rewards, at: clock.now, calendar: dateContext.calendar)
    }

    var bestStreak: Int { repository.rewards.bestStreak }

    var todaySessions: Int {
        _ = dateContext.dayRevision
        return RewardEngine.sessions(
            on: clock.now, state: repository.rewards, calendar: dateContext.calendar)
    }

    /// Whether today's morning slot already has a rewarded session (#3).
    var morningDoneToday: Bool {
        _ = dateContext.dayRevision
        return RewardEngine.isSlotDone(
            .morning,
            on: DayKey(date: clock.now, calendar: dateContext.calendar),
            state: repository.rewards
        )
    }

    /// Whether today's evening slot already has a rewarded session (#3).
    var eveningDoneToday: Bool {
        _ = dateContext.dayRevision
        return RewardEngine.isSlotDone(
            .evening,
            on: DayKey(date: clock.now, calendar: dateContext.calendar),
            state: repository.rewards
        )
    }

    /// Unlocked trophies in badge order (used by the mosaic workshop tray).
    var unlockedBadgeList: [BadgeID] {
        BadgeID.allCases.filter { repository.rewards.unlockedBadges.contains($0) }
    }

    /// The last `count` local days ending with today (used by Rewards).
    func recentDays(count: Int) -> [(day: DayKey, date: Date)] {
        _ = dateContext.dayRevision
        return RewardEngine.recentDays(
            endingAt: clock.now, count: count, calendar: dateContext.calendar)
    }

    /// Records a newly finished session at `date` and returns what the child
    /// earned. A saved in-progress session is consumed so a restored session
    /// can never be resumed and awarded twice (#8).
    @discardableResult
    func completeSession(at date: Date) -> CompletionReward {
        let reward = repository.updateRewards { rewards in
            RewardEngine.recordCompletion(
                state: &rewards,
                at: date,
                calendar: dateContext.calendar
            )
        }
        repository.setActiveSession(nil)
        repository.persist()
        return reward
    }
}
