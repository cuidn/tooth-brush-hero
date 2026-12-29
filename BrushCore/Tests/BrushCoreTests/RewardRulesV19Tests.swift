import XCTest

@testable import BrushCore

/// Tests for the v1.9 reward rules (#2 daily cap, #3 morning/evening slots,
/// #6 weekly streak forgiveness).
final class RewardRulesV19Tests: XCTestCase {
    private let calendar = TestSupport.berlinCalendar()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12, minute: Int = 0) -> Date {
        TestSupport.date(year, month, day, hour: hour, minute: minute, calendar: calendar)
    }

    @discardableResult
    private func complete(
        _ state: inout RewardState,
        _ year: Int,
        _ month: Int,
        _ day: Int,
        hour: Int = 12,
        minute: Int = 0
    ) -> CompletionReward {
        RewardEngine.recordCompletion(
            state: &state,
            at: date(year, month, day, hour: hour, minute: minute),
            calendar: calendar
        )
    }

    // MARK: - #2 Daily reward cap

    // C1
    func testThirdSessionOfTheDayIsCapped() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 10, hour: 7)
        _ = complete(&state, 2025, 5, 10, hour: 20)
        let afterTwo = state

        let third = complete(&state, 2025, 5, 10, hour: 21)
        XCTAssertTrue(third.isRewardCapped)
        XCTAssertEqual(third.coinsEarned, 0)
        XCTAssertEqual(third.totalCoins, 2)
        XCTAssertEqual(third.currentStreak, 1)
        XCTAssertEqual(third.bestStreak, 1)
        XCTAssertTrue(third.newBadges.isEmpty)
        XCTAssertEqual(third.daySessions, 2)
        XCTAssertFalse(third.isFirstToday)

        XCTAssertEqual(state, afterTwo, "A capped session must not change any reward counter")
        XCTAssertEqual(state.coins, 2)
        XCTAssertEqual(state.completedSessions, 2)
        XCTAssertEqual(state.sessionsByDay[TestSupport.day(2025, 5, 10)], 2)
        XCTAssertEqual(state.completedDays, [TestSupport.day(2025, 5, 10)])

        // Fourth and later sessions stay capped as well.
        let fourth = complete(&state, 2025, 5, 10, hour: 22)
        XCTAssertTrue(fourth.isRewardCapped)
        XCTAssertEqual(state, afterTwo)
    }

    // C2
    func testCapResetsAtLocalMidnight() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 10, hour: 7)
        _ = complete(&state, 2025, 5, 10, hour: 20)
        XCTAssertTrue(complete(&state, 2025, 5, 10, hour: 23, minute: 59).isRewardCapped)

        // 00:00 local is already the next day in Berlin.
        let nextDay = complete(&state, 2025, 5, 11, hour: 0, minute: 0)
        XCTAssertFalse(nextDay.isRewardCapped)
        XCTAssertEqual(nextDay.coinsEarned, 1)
        XCTAssertEqual(nextDay.totalCoins, 3)
        XCTAssertEqual(nextDay.currentStreak, 2)
        XCTAssertEqual(nextDay.daySessions, 1)
        XCTAssertTrue(nextDay.isFirstToday)
        XCTAssertEqual(nextDay.dayPart, .morning)
    }

    // C3
    func testCapAppliesToPastDaysWithoutTouchingTheStreak() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 10, hour: 7)
        _ = complete(&state, 2025, 5, 10, hour: 20)
        _ = complete(&state, 2025, 5, 11, hour: 7)
        let before = state

        let pastCapped = complete(&state, 2025, 5, 10, hour: 21)
        XCTAssertTrue(pastCapped.isRewardCapped)
        XCTAssertEqual(pastCapped.currentStreak, 2)
        XCTAssertEqual(state, before)
        XCTAssertEqual(state.lastCompletedDay, TestSupport.day(2025, 5, 11))
        XCTAssertEqual(state.currentStreak, 2)
    }

    // C4
    func testPastUncappedDayIsRewardedWithoutChangingTheStreak() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 10)
        _ = complete(&state, 2025, 5, 11)
        let reward = complete(&state, 2025, 5, 9, hour: 20)

        XCTAssertFalse(reward.isRewardCapped)
        XCTAssertEqual(reward.coinsEarned, 1)
        XCTAssertEqual(state.coins, 3)
        XCTAssertEqual(state.completedSessions, 3)
        XCTAssertEqual(state.sessionsByDay[TestSupport.day(2025, 5, 9)], 1)
        XCTAssertTrue(state.completedDays.contains(TestSupport.day(2025, 5, 9)))
        XCTAssertEqual(state.morningDays.contains(TestSupport.day(2025, 5, 9)), false)
        XCTAssertTrue(state.eveningDays.contains(TestSupport.day(2025, 5, 9)))
        XCTAssertEqual(state.currentStreak, 2)
        XCTAssertEqual(state.lastCompletedDay, TestSupport.day(2025, 5, 11))
        XCTAssertFalse(reward.streakWasReset)
    }

    // C5
    func testExistingSavesKeepCoinsBadgesAndStreaksOnUpgrade() throws {
        let json = """
            {
              "coins": 7,
              "completedSessions": 7,
              "currentStreak": 4,
              "bestStreak": 4,
              "lastCompletedDay": {"year": 2025, "month": 5, "day": 11},
              "completedDays": [
                {"year": 2025, "month": 5, "day": 10},
                {"year": 2025, "month": 5, "day": 11}
              ],
              "sessionsByDay": [
                {"year": 2025, "month": 5, "day": 10}, 1,
                {"year": 2025, "month": 5, "day": 11}, 2
              ],
              "unlockedBadges": ["ersteBuerste", "doppelPutzer", "dreiTage"]
            }
            """
        // sessionsByDay is a dictionary keyed by DayKey; easier to build by
        // encoding a legacy-shaped object from a current state.
        var legacy = RewardState(
            coins: 7,
            completedSessions: 7,
            currentStreak: 4,
            bestStreak: 4,
            lastCompletedDay: TestSupport.day(2025, 5, 11),
            completedDays: [TestSupport.day(2025, 5, 10), TestSupport.day(2025, 5, 11)],
            sessionsByDay: [
                TestSupport.day(2025, 5, 10): 1,
                TestSupport.day(2025, 5, 11): 2,
            ],
            unlockedBadges: [.ersteBuerste, .doppelPutzer, .dreiTage]
        )
        var object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(legacy)) as? [String: Any]
        )
        object.removeValue(forKey: "morningDays")
        object.removeValue(forKey: "eveningDays")
        object.removeValue(forKey: "lastFreezeWeek")
        let decoded = try JSONDecoder().decode(
            RewardState.self,
            from: JSONSerialization.data(withJSONObject: object)
        )

        XCTAssertEqual(decoded.coins, 7)
        XCTAssertEqual(decoded.completedSessions, 7)
        XCTAssertEqual(decoded.currentStreak, 4)
        XCTAssertEqual(decoded.bestStreak, 4)
        XCTAssertEqual(decoded.unlockedBadges, [.ersteBuerste, .doppelPutzer, .dreiTage])
        XCTAssertEqual(decoded.lastCompletedDay, TestSupport.day(2025, 5, 11))
        XCTAssertNil(decoded.lastFreezeWeek)
        // Migration approximation: two sessions fill both slots, a single
        // session counts as the morning routine.
        XCTAssertEqual(decoded.morningDays, [TestSupport.day(2025, 5, 10), TestSupport.day(2025, 5, 11)])
        XCTAssertEqual(decoded.eveningDays, [TestSupport.day(2025, 5, 11)])
        _ = json
        legacy.coins = 0
    }

    // C6
    func testNewFormatEmptySlotSetsAreNotReDerived() throws {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 10, hour: 7)
        var object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any]
        )
        // New format explicitly stores the sets; keep them as written even if
        // they are empty (e.g. a hand-edited or future save).
        object["morningDays"] = []
        object["eveningDays"] = []
        let decoded = try JSONDecoder().decode(
            RewardState.self,
            from: JSONSerialization.data(withJSONObject: object)
        )
        XCTAssertTrue(decoded.morningDays.isEmpty)
        XCTAssertTrue(decoded.eveningDays.isEmpty)
        XCTAssertEqual(decoded.coins, 1)
        XCTAssertEqual(decoded.sessionsByDay[TestSupport.day(2025, 5, 10)], 1)
    }

    // C7
    func testDayPartBoundaryAt14Local() {
        XCTAssertEqual(RewardEngine.dayPart(of: date(2025, 5, 10, hour: 7), calendar: calendar), .morning)
        XCTAssertEqual(RewardEngine.dayPart(of: date(2025, 5, 10, hour: 13, minute: 59), calendar: calendar), .morning)
        XCTAssertEqual(RewardEngine.dayPart(of: date(2025, 5, 10, hour: 14, minute: 0), calendar: calendar), .evening)
        XCTAssertEqual(RewardEngine.dayPart(of: date(2025, 5, 10, hour: 23, minute: 59), calendar: calendar), .evening)
    }

    // C8
    func testSlotsAreFilledByTimeOfDay() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 10, hour: 7)
        let day = TestSupport.day(2025, 5, 10)
        XCTAssertTrue(RewardEngine.isSlotDone(.morning, on: day, state: state))
        XCTAssertFalse(RewardEngine.isSlotDone(.evening, on: day, state: state))

        _ = complete(&state, 2025, 5, 10, hour: 20)
        XCTAssertTrue(RewardEngine.isSlotDone(.morning, on: day, state: state))
        XCTAssertTrue(RewardEngine.isSlotDone(.evening, on: day, state: state))

        // Two morning sessions only fill the morning slot; the day's reward
        // cap is reached, the evening slot stays open.
        var morningOnly = RewardState()
        _ = complete(&morningOnly, 2025, 5, 10, hour: 7)
        _ = complete(&morningOnly, 2025, 5, 10, hour: 9)
        XCTAssertTrue(RewardEngine.isSlotDone(.morning, on: day, state: morningOnly))
        XCTAssertFalse(RewardEngine.isSlotDone(.evening, on: day, state: morningOnly))
        let eveningAttempt = complete(&morningOnly, 2025, 5, 10, hour: 20)
        XCTAssertTrue(eveningAttempt.isRewardCapped)
        XCTAssertFalse(RewardEngine.isSlotDone(.evening, on: day, state: morningOnly))
    }

    // C9
    func testStreakStillCountsOneRewardedSessionPerDay() {
        var state = RewardState()
        let first = complete(&state, 2025, 5, 10, hour: 20)
        let second = complete(&state, 2025, 5, 11, hour: 7)
        XCTAssertEqual(first.dayPart, .evening)
        XCTAssertEqual(second.dayPart, .morning)
        XCTAssertEqual(second.currentStreak, 2)
        XCTAssertEqual(state.morningDays, [TestSupport.day(2025, 5, 11)])
        XCTAssertEqual(state.eveningDays, [TestSupport.day(2025, 5, 10)])
    }

    // MARK: - #6 Weekly streak forgiveness

    // F1
    func testSingleMissedDayUsesTheWeeklyFreeze() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 5, hour: 8)  // Monday
        _ = complete(&state, 2025, 5, 6, hour: 8)  // Tuesday
        let reward = complete(&state, 2025, 5, 8, hour: 8)  // Thursday, May 7 missed

        XCTAssertTrue(reward.isStreakForgiven)
        XCTAssertFalse(reward.streakWasReset)
        XCTAssertEqual(reward.currentStreak, 3)
        XCTAssertEqual(reward.bestStreak, 3)
        XCTAssertEqual(state.currentStreak, 3)
        XCTAssertEqual(state.lastFreezeWeek, TestSupport.day(2025, 5, 5))
        XCTAssertEqual(state.lastCompletedDay, TestSupport.day(2025, 5, 8))
    }

    // F2
    func testSecondSingleDayMissInTheSameWeekResetsTheStreak() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 5, hour: 8)
        _ = complete(&state, 2025, 5, 6, hour: 8)
        _ = complete(&state, 2025, 5, 8, hour: 8)  // uses the week's freeze
        let reward = complete(&state, 2025, 5, 10, hour: 8)  // May 9 missed again

        XCTAssertFalse(reward.isStreakForgiven)
        XCTAssertTrue(reward.streakWasReset)
        XCTAssertEqual(reward.currentStreak, 1)
        XCTAssertEqual(reward.bestStreak, 3)
        XCTAssertEqual(state.currentStreak, 1)
        XCTAssertEqual(state.lastFreezeWeek, TestSupport.day(2025, 5, 5), "The freeze is not consumed twice")
    }

    // F3
    func testGapOfThreeDaysResetsWithoutConsumingTheFreeze() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 5, hour: 8)
        _ = complete(&state, 2025, 5, 6, hour: 8)
        let reset = complete(&state, 2025, 5, 9, hour: 8)  // May 7 and 8 missed

        XCTAssertTrue(reset.streakWasReset)
        XCTAssertFalse(reset.isStreakForgiven)
        XCTAssertEqual(reset.currentStreak, 1)
        XCTAssertEqual(reset.bestStreak, 2)
        XCTAssertNil(state.lastFreezeWeek, "An unrecoverable gap does not consume the weekly freeze")

        // The freeze is still available for a single missed day later that week.
        let forgiven = complete(&state, 2025, 5, 11, hour: 8)  // May 10 missed
        XCTAssertTrue(forgiven.isStreakForgiven)
        XCTAssertEqual(forgiven.currentStreak, 2)
        XCTAssertEqual(state.lastFreezeWeek, TestSupport.day(2025, 5, 5))
    }

    // F4
    func testFreezeBecomesAvailableAgainInTheNextWeek() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 5, hour: 8)
        _ = complete(&state, 2025, 5, 6, hour: 8)
        _ = complete(&state, 2025, 5, 8, hour: 8)  // freeze of week May 5 used, streak 3
        _ = complete(&state, 2025, 5, 9, hour: 8)
        _ = complete(&state, 2025, 5, 10, hour: 8)
        _ = complete(&state, 2025, 5, 11, hour: 8)  // streak 6
        let reward = complete(&state, 2025, 5, 13, hour: 8)  // May 12 missed, new week

        XCTAssertTrue(reward.isStreakForgiven)
        XCTAssertEqual(reward.currentStreak, 7)
        XCTAssertEqual(state.lastFreezeWeek, TestSupport.day(2025, 5, 12))
    }

    // F5
    func testFreezeAcrossDSTBoundary() {
        var state = RewardState()
        _ = complete(&state, 2025, 3, 28, hour: 8)
        _ = complete(&state, 2025, 3, 29, hour: 8)
        let reward = complete(&state, 2025, 3, 31, hour: 8)  // DST switch on Mar 30

        XCTAssertTrue(reward.isStreakForgiven)
        XCTAssertEqual(reward.currentStreak, 3)
        XCTAssertEqual(state.lastFreezeWeek, TestSupport.day(2025, 3, 31))
    }

    // F6
    func testFreezeAcrossMonthBoundary() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 30, hour: 8)
        _ = complete(&state, 2025, 5, 31, hour: 8)
        let reward = complete(&state, 2025, 6, 2, hour: 8)  // June 1 missed

        XCTAssertTrue(reward.isStreakForgiven)
        XCTAssertEqual(reward.currentStreak, 3)
        XCTAssertEqual(state.lastFreezeWeek, TestSupport.day(2025, 6, 2))
    }

    // F7
    func testFreezeAcrossYearBoundary() {
        var state = RewardState()
        _ = complete(&state, 2025, 12, 30, hour: 8)
        _ = complete(&state, 2025, 12, 31, hour: 8)
        let reward = complete(&state, 2026, 1, 2, hour: 8)  // Jan 1 missed

        XCTAssertTrue(reward.isStreakForgiven)
        XCTAssertEqual(reward.currentStreak, 3)
        XCTAssertEqual(state.lastFreezeWeek, TestSupport.day(2025, 12, 29))
    }

    // F8
    func testActiveStreakWithFreezeAvailability() {
        var state = RewardState()
        _ = complete(&state, 2025, 5, 10, hour: 8)
        _ = complete(&state, 2025, 5, 11, hour: 8)

        // Monday May 12: yesterday completed, streak alive.
        XCTAssertEqual(RewardEngine.activeStreak(of: state, at: date(2025, 5, 12), calendar: calendar), 2)
        // Tuesday May 13: one missed day, freeze available -> still displayed.
        XCTAssertEqual(RewardEngine.activeStreak(of: state, at: date(2025, 5, 13), calendar: calendar), 2)
        // Wednesday May 14: two missed days -> displayed as 0.
        XCTAssertEqual(RewardEngine.activeStreak(of: state, at: date(2025, 5, 14), calendar: calendar), 0)

        // Once the week's freeze is consumed, the single missed day shows 0.
        var consumed = state
        consumed.lastFreezeWeek = TestSupport.day(2025, 5, 12)
        XCTAssertEqual(RewardEngine.activeStreak(of: consumed, at: date(2025, 5, 13), calendar: calendar), 0)
        // A freeze consumed in an earlier week does not block the new week.
        var earlier = state
        earlier.lastFreezeWeek = TestSupport.day(2025, 5, 5)
        XCTAssertEqual(RewardEngine.activeStreak(of: earlier, at: date(2025, 5, 13), calendar: calendar), 2)
    }

    // F9
    func testWeekStartMondayIsLocaleIndependent() {
        XCTAssertEqual(DayKey(year: 2025, month: 5, day: 12).weekStartMonday, DayKey(year: 2025, month: 5, day: 12))
        XCTAssertEqual(DayKey(year: 2025, month: 5, day: 11).weekStartMonday, DayKey(year: 2025, month: 5, day: 5))
        XCTAssertEqual(DayKey(year: 2025, month: 1, day: 1).weekStartMonday, DayKey(year: 2024, month: 12, day: 30))
        XCTAssertEqual(DayKey(year: 2024, month: 12, day: 30).weekStartMonday, DayKey(year: 2024, month: 12, day: 30))
    }

    // F10
    func testFirstEverCompletionNeverReportsAFreezeOrReset() {
        var state = RewardState()
        let reward = complete(&state, 2025, 5, 5, hour: 8)
        XCTAssertFalse(reward.isStreakForgiven)
        XCTAssertFalse(reward.streakWasReset)
        XCTAssertEqual(reward.currentStreak, 1)
        XCTAssertNil(state.lastFreezeWeek)
    }
}
