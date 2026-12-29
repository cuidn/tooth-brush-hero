import XCTest

@testable import BrushCore

final class RewardEngineTests: XCTestCase {
    private let calendar = TestSupport.berlinCalendar()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        TestSupport.date(year, month, day, hour: hour, minute: minute, calendar: calendar)
    }

    private func complete(
        _ state: inout RewardState,
        on year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 12
    ) -> CompletionReward {
        RewardEngine.recordCompletion(
            state: &state,
            at: date(year, month, day, hour: hour),
            calendar: calendar
        )
    }

    // R1
    func testFirstCompletion() {
        var state = RewardState()
        let reward = RewardEngine.recordCompletion(state: &state, at: date(2025, 5, 10), calendar: calendar)
        XCTAssertEqual(reward.coinsEarned, 1)
        XCTAssertEqual(reward.totalCoins, 1)
        XCTAssertEqual(reward.currentStreak, 1)
        XCTAssertEqual(reward.bestStreak, 1)
        XCTAssertEqual(reward.daySessions, 1)
        XCTAssertTrue(reward.isFirstToday)
        XCTAssertEqual(reward.newBadges, [.ersteBuerste])
        XCTAssertEqual(state.coins, 1)
        XCTAssertEqual(state.completedSessions, 1)
        XCTAssertEqual(state.currentStreak, 1)
        XCTAssertEqual(state.bestStreak, 1)
        XCTAssertEqual(state.lastCompletedDay, TestSupport.day(2025, 5, 10))
        XCTAssertEqual(state.completedDays, [TestSupport.day(2025, 5, 10)])
        XCTAssertEqual(state.sessionsByDay[TestSupport.day(2025, 5, 10)], 1)
        XCTAssertEqual(state.unlockedBadges, [.ersteBuerste])
    }

    // R2
    func testSecondCompletionOnSameDay() {
        var state = RewardState()
        _ = complete(&state, on: 2025, 5, 10, hour: 7)

        var second = RewardState()
        second = state
        let reward = RewardEngine.recordCompletion(
            state: &second,
            at: date(2025, 5, 10, hour: 20),
            calendar: calendar
        )
        XCTAssertEqual(reward.coinsEarned, 1)
        XCTAssertEqual(reward.totalCoins, 2)
        XCTAssertEqual(reward.currentStreak, 1)
        XCTAssertEqual(reward.bestStreak, 1)
        XCTAssertEqual(reward.daySessions, 2)
        XCTAssertFalse(reward.isFirstToday)
        XCTAssertEqual(reward.newBadges, [.doppelPutzer])
        XCTAssertEqual(second.completedSessions, 2)
        XCTAssertEqual(second.completedDays.count, 1)
        XCTAssertEqual(second.sessionsByDay[TestSupport.day(2025, 5, 10)], 2)
    }

    // R3
    func testConsecutiveDaysIncreaseStreak() {
        var state = RewardState()
        _ = complete(&state, on: 2025, 5, 10)
        let second = complete(&state, on: 2025, 5, 11)
        XCTAssertEqual(second.currentStreak, 2)
        XCTAssertEqual(second.bestStreak, 2)
        XCTAssertTrue(second.newBadges.isEmpty)
        let third = complete(&state, on: 2025, 5, 12)
        XCTAssertEqual(third.currentStreak, 3)
    }

    // R4
    func testGapResetsStreakButKeepsBest() {
        var state = RewardState()
        _ = complete(&state, on: 2025, 5, 10)
        _ = complete(&state, on: 2025, 5, 11)
        let afterGap = complete(&state, on: 2025, 5, 14)
        XCTAssertEqual(afterGap.currentStreak, 1)
        XCTAssertEqual(afterGap.bestStreak, 2)
        XCTAssertEqual(state.lastCompletedDay, TestSupport.day(2025, 5, 14))
    }

    // R5
    func testThreeDayBadgeUnlocksOnThirdConsecutiveDay() {
        var state = RewardState()
        let day1 = complete(&state, on: 2025, 5, 10)
        let day2 = complete(&state, on: 2025, 5, 11)
        let day3 = complete(&state, on: 2025, 5, 12)
        XCTAssertEqual(day1.newBadges, [.ersteBuerste])
        XCTAssertFalse(day2.newBadges.contains(.dreiTage))
        XCTAssertTrue(day3.newBadges.contains(.dreiTage))
        XCTAssertTrue(state.unlockedBadges.contains(.dreiTage))
    }

    // R6
    func testSevenDayBadgeIsOnlyReportedOnce() {
        var state = RewardState()
        var unlockedOnDay: [Int: [BadgeID]] = [:]
        for offset in 0..<8 {
            let reward = complete(&state, on: 2025, 6, 1 + offset)
            unlockedOnDay[offset + 1] = reward.newBadges
        }
        XCTAssertFalse((unlockedOnDay[6] ?? []).contains(.siebenTage))
        XCTAssertTrue((unlockedOnDay[7] ?? []).contains(.siebenTage))
        XCTAssertFalse((unlockedOnDay[8] ?? []).contains(.siebenTage))
        XCTAssertEqual(state.currentStreak, 8)
        XCTAssertEqual(state.bestStreak, 8)
    }

    // R7
    func testFourteenDayBadge() {
        var state = RewardState()
        var day14Badges: [BadgeID] = []
        for offset in 0..<14 {
            let reward = complete(&state, on: 2025, 7, 1 + offset)
            if offset == 13 { day14Badges = reward.newBadges }
        }
        XCTAssertTrue(day14Badges.contains(.vierzehnTage))
        XCTAssertTrue(state.unlockedBadges.contains(.vierzehnTage))
        XCTAssertEqual(state.bestStreak, 14)
    }

    // R8
    func testFiveSessionBadge() {
        var state = RewardState()
        var fifth: CompletionReward?
        for session in 0..<5 {
            let reward = complete(&state, on: 2025, 8, 1 + session)
            if session == 4 { fifth = reward }
        }
        XCTAssertEqual(fifth?.newBadges, [.fleissigerPutzer])
    }

    // R9
    func testTenAndThirtySessionBadges() {
        var state = RewardState()
        var badgesAtTen: [BadgeID] = []
        var badgesAtThirty: [BadgeID] = []
        for session in 0..<30 {
            // Spread over days (one every other day) so streak badges don't mix in.
            let dayIndex = session * 2
            let reward = complete(&state, on: 2025, 9, 1 + dayIndex)
            if session == 9 { badgesAtTen = reward.newBadges }
            if session == 29 { badgesAtThirty = reward.newBadges }
        }
        XCTAssertTrue(badgesAtTen.contains(.zehnPutzer))
        XCTAssertTrue(badgesAtThirty.contains(.dreissigPutzer))
        XCTAssertEqual(state.completedSessions, 30)
    }

    // R10
    func testCompletionInThePastDoesNotAlterStreak() {
        var state = RewardState()
        _ = complete(&state, on: 2025, 5, 10)
        let reward = complete(&state, on: 2025, 5, 8)
        XCTAssertEqual(reward.currentStreak, 1)
        XCTAssertEqual(state.lastCompletedDay, TestSupport.day(2025, 5, 10))
        XCTAssertEqual(state.coins, 2)
        XCTAssertEqual(state.completedSessions, 2)
        XCTAssertTrue(state.completedDays.contains(TestSupport.day(2025, 5, 8)))
        XCTAssertEqual(state.currentStreak, 1)
        XCTAssertTrue(reward.newBadges.isEmpty)
    }

    // R11
    func testActiveStreakDisplay() {
        var state = RewardState()
        XCTAssertEqual(RewardEngine.activeStreak(of: state, at: date(2025, 5, 10), calendar: calendar), 0)

        _ = complete(&state, on: 2025, 5, 10)
        _ = complete(&state, on: 2025, 5, 11)
        // Completed today.
        XCTAssertEqual(RewardEngine.activeStreak(of: state, at: date(2025, 5, 11), calendar: calendar), 2)
        // Completed yesterday: streak is still alive until today ends.
        XCTAssertEqual(RewardEngine.activeStreak(of: state, at: date(2025, 5, 12), calendar: calendar), 2)
        // One missed day (May 12) is still alive on May 13 because this
        // week's freeze is available (#6); two missed days (May 14) are not.
        XCTAssertEqual(RewardEngine.activeStreak(of: state, at: date(2025, 5, 13), calendar: calendar), 2)
        XCTAssertEqual(RewardEngine.activeStreak(of: state, at: date(2025, 5, 14), calendar: calendar), 0)
        // Clock turned back: do not punish the child.
        XCTAssertEqual(RewardEngine.activeStreak(of: state, at: date(2025, 5, 9), calendar: calendar), 2)

        // With the freeze already consumed for the week of May 12, the single
        // missed day is no longer displayed as alive.
        var consumed = state
        consumed.lastFreezeWeek = TestSupport.day(2025, 5, 12)
        XCTAssertEqual(RewardEngine.activeStreak(of: consumed, at: date(2025, 5, 13), calendar: calendar), 0)
    }

    // R12
    func testStreakAcrossMonthBoundary() {
        var state = RewardState()
        _ = complete(&state, on: 2025, 1, 31)
        let reward = complete(&state, on: 2025, 2, 1)
        XCTAssertEqual(reward.currentStreak, 2)
        XCTAssertEqual(state.lastCompletedDay, TestSupport.day(2025, 2, 1))
    }

    // R13
    func testStreakAcrossYearBoundary() {
        var state = RewardState()
        _ = complete(&state, on: 2025, 12, 31, hour: 23)
        let reward = complete(&state, on: 2026, 1, 1, hour: 0)
        XCTAssertEqual(reward.currentStreak, 2)
    }

    // R14
    func testLocalCalendarDayDecidesStreak() {
        var state = RewardState()
        // 00:30 on Jan 1 in Berlin is Dec 31 in UTC. With the Berlin calendar
        // both completions are still on consecutive *local* days.
        _ = RewardEngine.recordCompletion(
            state: &state,
            at: TestSupport.date(2024, 12, 31, hour: 23, minute: 50, calendar: calendar),
            calendar: calendar
        )
        let reward = RewardEngine.recordCompletion(
            state: &state,
            at: TestSupport.date(2025, 1, 1, hour: 0, minute: 30, calendar: calendar),
            calendar: calendar
        )
        XCTAssertEqual(reward.currentStreak, 2)
        XCTAssertEqual(
            state.completedDays,
            [
                TestSupport.day(2024, 12, 31),
                TestSupport.day(2025, 1, 1),
            ])
    }

    func testSessionsOnDateAndDayTracking() {
        var state = RewardState()
        _ = complete(&state, on: 2025, 5, 10, hour: 7)
        _ = complete(&state, on: 2025, 5, 10, hour: 20)
        XCTAssertEqual(RewardEngine.sessions(on: date(2025, 5, 10), state: state, calendar: calendar), 2)
        XCTAssertEqual(RewardEngine.sessions(on: date(2025, 5, 11), state: state, calendar: calendar), 0)
        XCTAssertEqual(state.completedDays.count, 1)
    }

    func testDoppelPutzerRequiresTwoSessionsOnOneDay() {
        var state = RewardState()
        _ = complete(&state, on: 2025, 5, 10)
        let nextDay = complete(&state, on: 2025, 5, 11)
        XCTAssertFalse(nextDay.newBadges.contains(.doppelPutzer))
        let secondToday = complete(&state, on: 2025, 5, 11, hour: 21)
        XCTAssertTrue(secondToday.newBadges.contains(.doppelPutzer))
    }
}
