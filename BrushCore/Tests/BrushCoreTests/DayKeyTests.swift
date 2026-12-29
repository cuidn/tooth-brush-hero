import XCTest

@testable import BrushCore

final class DayKeyTests: XCTestCase {
    private let calendar = TestSupport.berlinCalendar()

    // D1
    func testDayKeyUsesLocalCalendarDay() {
        // 00:30 in Berlin on New Year's Day is still the previous day in UTC.
        let date = TestSupport.date(2025, 1, 1, hour: 0, minute: 30, calendar: calendar)
        XCTAssertEqual(DayKey(date: date, calendar: calendar), DayKey(year: 2025, month: 1, day: 1))

        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        XCTAssertEqual(DayKey(date: date, calendar: utc), DayKey(year: 2024, month: 12, day: 31))
    }

    // D2
    func testDayDifferences() {
        XCTAssertEqual(DayKey(year: 2025, month: 5, day: 10).days(until: DayKey(year: 2025, month: 5, day: 10)), 0)
        XCTAssertEqual(DayKey(year: 2025, month: 5, day: 10).days(until: DayKey(year: 2025, month: 5, day: 11)), 1)
        XCTAssertEqual(DayKey(year: 2025, month: 5, day: 31).days(until: DayKey(year: 2025, month: 6, day: 1)), 1)
        XCTAssertEqual(DayKey(year: 2025, month: 12, day: 31).days(until: DayKey(year: 2026, month: 1, day: 1)), 1)
        XCTAssertEqual(DayKey(year: 2025, month: 5, day: 11).days(until: DayKey(year: 2025, month: 5, day: 10)), -1)
    }

    // D3
    func testLeapYearAndNonLeapYearBoundaries() {
        XCTAssertEqual(TestSupport.day(2024, 2, 28).days(until: TestSupport.day(2024, 2, 29)), 1)
        XCTAssertEqual(TestSupport.day(2024, 2, 28).days(until: TestSupport.day(2024, 3, 1)), 2)
        XCTAssertEqual(TestSupport.day(2024, 2, 29).days(until: TestSupport.day(2024, 3, 1)), 1)
        XCTAssertEqual(TestSupport.day(2023, 2, 28).days(until: TestSupport.day(2023, 3, 1)), 1)
        // 2100 is not a leap year.
        XCTAssertEqual(TestSupport.day(2100, 2, 28).days(until: TestSupport.day(2100, 3, 1)), 1)
    }

    // D4
    func testMonthAndYearBoundaries() {
        XCTAssertEqual(TestSupport.day(2025, 1, 31).days(until: TestSupport.day(2025, 2, 1)), 1)
        XCTAssertEqual(TestSupport.day(2025, 12, 31).days(until: TestSupport.day(2026, 1, 1)), 1)
        XCTAssertEqual(TestSupport.day(2026, 3, 1).days(until: TestSupport.day(2025, 12, 31)), -60)
    }

    // D5
    func testComparable() {
        let keys = [
            TestSupport.day(2026, 1, 1),
            TestSupport.day(2025, 12, 31),
            TestSupport.day(2024, 2, 29),
            TestSupport.day(2025, 1, 1),
        ]
        let sorted = keys.sorted()
        XCTAssertEqual(
            sorted,
            [
                TestSupport.day(2024, 2, 29),
                TestSupport.day(2025, 1, 1),
                TestSupport.day(2025, 12, 31),
                TestSupport.day(2026, 1, 1),
            ])
        XCTAssertTrue(TestSupport.day(2025, 1, 1) < TestSupport.day(2025, 1, 2))
        XCTAssertFalse(TestSupport.day(2025, 1, 2) < TestSupport.day(2025, 1, 2))
    }

    // D6
    func testCodableRoundTrip() throws {
        let key = TestSupport.day(2025, 7, 4)
        let data = try JSONEncoder().encode(key)
        let decoded = try JSONDecoder().decode(DayKey.self, from: data)
        XCTAssertEqual(decoded, key)
        XCTAssertEqual(key.description, "2025-07-04")
    }

    // D7
    func testLargeSpan() {
        XCTAssertEqual(TestSupport.day(2000, 1, 1).days(until: TestSupport.day(2100, 1, 1)), 36_525)
        XCTAssertEqual(TestSupport.day(1970, 1, 1).dayNumber, 2_440_588)
    }

    func testAddingDays() {
        XCTAssertEqual(TestSupport.day(2024, 2, 28).adding(days: 1), TestSupport.day(2024, 2, 29))
        XCTAssertEqual(TestSupport.day(2024, 2, 28).adding(days: 2), TestSupport.day(2024, 3, 1))
        XCTAssertEqual(TestSupport.day(2025, 12, 31).adding(days: 1), TestSupport.day(2026, 1, 1))
        XCTAssertEqual(TestSupport.day(2025, 1, 1).adding(days: -1), TestSupport.day(2024, 12, 31))
    }

    func testRecentDays() {
        let now = TestSupport.date(2025, 3, 3, hour: 9, calendar: calendar)
        let days = RewardEngine.recentDays(endingAt: now, count: 5, calendar: calendar)
        XCTAssertEqual(days.count, 5)
        XCTAssertEqual(
            days.map(\.day),
            [
                TestSupport.day(2025, 2, 27),
                TestSupport.day(2025, 2, 28),
                TestSupport.day(2025, 3, 1),
                TestSupport.day(2025, 3, 2),
                TestSupport.day(2025, 3, 3),
            ])
        XCTAssertTrue(RewardEngine.recentDays(endingAt: now, count: 0, calendar: calendar).isEmpty)
    }
}
