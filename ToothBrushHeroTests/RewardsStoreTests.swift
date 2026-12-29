import BrushCore
import XCTest

@testable import ToothBrushHero

@MainActor
final class RewardsStoreTests: XCTestCase {

    private func makeStore(
        progress: AppProgress = AppProgress(),
        clock: FakeClock = FakeClock(),
        store: FakeStore = FakeStore()
    ) -> (RewardsStore, ProgressRepository, AppDateContext, FakeStore, FakeClock) {
        store.stored = progress
        let repository = ProgressRepository(store: store, clock: clock, options: LaunchOptions())
        let dateContext = AppDateContext(clock: clock, calendar: TestCalendar.berlin())
        let rewards = RewardsStore(
            repository: repository, dateContext: dateContext, clock: clock)
        return (rewards, repository, dateContext, store, clock)
    }

    func testCompleteSessionAwardsAndPersistsOnce() {
        let (rewards, repository, _, store, clock) = makeStore()

        let reward = rewards.completeSession(at: clock.now)
        XCTAssertEqual(reward.coinsEarned, 1)
        XCTAssertEqual(reward.newBadges, [.ersteBuerste])
        XCTAssertEqual(rewards.coins, 1)
        XCTAssertEqual(repository.rewards.completedSessions, 1)
        XCTAssertEqual(store.stored.rewards.coins, 1)
        XCTAssertEqual(store.saveCount, 1)
    }

    func testCompleteSessionConsumesActiveSessionInTheSameSave() {
        let clock = FakeClock()
        var progress = AppProgress()
        progress.activeSession = ActiveSessionRecord(
            schedule: BrushSchedule(mode: .threeMinutes, zoneDuration: 10),
            elapsed: 30,
            savedAt: clock.now
        )
        let (rewards, repository, _, store, _) = makeStore(progress: progress, clock: clock)

        rewards.completeSession(at: clock.now)

        XCTAssertNil(repository.activeSession)
        XCTAssertNil(store.stored.activeSession)
        XCTAssertEqual(store.saveCount, 1)
    }

    func testThirdSessionOfTheDayIsCapped() {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 12, 10, 0), uptime: 100)
        let (rewards, _, _, _, _) = makeStore(clock: clock)

        XCTAssertEqual(rewards.completeSession(at: clock.now).coinsEarned, 1)
        XCTAssertEqual(rewards.completeSession(at: clock.now).coinsEarned, 1)
        let third = rewards.completeSession(at: clock.now)

        XCTAssertTrue(third.isRewardCapped)
        XCTAssertEqual(third.coinsEarned, 0)
        XCTAssertEqual(rewards.coins, 2)
        XCTAssertEqual(rewards.todaySessions, 2)
    }

    func testDerivedDayStateUsesInjectedClockAndDateRefresh() {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 12, 8, 0), uptime: 100)
        let (rewards, _, dateContext, _, _) = makeStore(clock: clock)

        XCTAssertFalse(rewards.morningDoneToday)
        XCTAssertFalse(rewards.eveningDoneToday)
        rewards.completeSession(at: clock.now)
        XCTAssertTrue(rewards.morningDoneToday)
        XCTAssertFalse(rewards.eveningDoneToday)
        XCTAssertEqual(rewards.todaySessions, 1)
        XCTAssertEqual(rewards.activeStreak, 1)

        clock.advanceWallClock(24 * 60 * 60)
        dateContext.refresh()
        XCTAssertFalse(rewards.morningDoneToday)
        XCTAssertEqual(rewards.todaySessions, 0)
        XCTAssertEqual(rewards.activeStreak, 1)

        clock.advanceWallClock(3 * 24 * 60 * 60)
        dateContext.refresh()
        XCTAssertEqual(rewards.activeStreak, 0)
    }

    func testRecentDaysEndsWithToday() {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 12, 20, 0), uptime: 100)
        let (rewards, _, _, _, _) = makeStore(clock: clock)

        let days = rewards.recentDays(count: 3)
        XCTAssertEqual(
            days.map { $0.day },
            [
                DayKey(year: 2025, month: 5, day: 10),
                DayKey(year: 2025, month: 5, day: 11),
                DayKey(year: 2025, month: 5, day: 12),
            ])
    }

    func testUnlockedBadgeListUsesCatalogOrder() {
        var progress = AppProgress()
        progress.rewards.unlockedBadges = [.dreissigPutzer, .ersteBuerste, .siebenTage]
        let (rewards, _, _, _, _) = makeStore(progress: progress)

        XCTAssertEqual(rewards.unlockedBadgeList, [.ersteBuerste, .siebenTage, .dreissigPutzer])
    }
}
