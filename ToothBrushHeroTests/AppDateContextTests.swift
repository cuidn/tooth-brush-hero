import XCTest

@testable import ToothBrushHero

@MainActor
final class AppDateContextTests: XCTestCase {

    func testRefreshIncrementsRevisionAndKeepsPinnedCalendar() {
        let pinned = TestCalendar.berlin()
        let context = AppDateContext(clock: FakeClock(), calendar: pinned)

        context.refresh()
        XCTAssertEqual(context.dayRevision, 1)
        XCTAssertEqual(context.calendar, pinned)
    }

    func testCalendarDayNotificationRefreshesDayRevision() async throws {
        let context = AppDateContext(clock: FakeClock(), calendar: TestCalendar.berlin())
        let before = context.dayRevision
        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(context.dayRevision, before + 1)
    }

    func testUnpinnedCalendarCanBeRefreshed() {
        let context = AppDateContext(clock: FakeClock())
        context.refresh()
        XCTAssertEqual(context.dayRevision, 1)
        XCTAssertEqual(context.calendar.timeZone, Calendar.current.timeZone)
    }
}
