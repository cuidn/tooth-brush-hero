import XCTest

@testable import BrushCore

final class BrushScheduleTests: XCTestCase {

    // S1
    func testThreeMinuteModeHasSixZonesOfThirtySeconds() {
        let schedule = BrushSchedule.standardThreeMinutes
        XCTAssertEqual(schedule.count, 6)
        XCTAssertEqual(schedule.totalDuration, 180)
        XCTAssertEqual(
            schedule.zones.map(\.id),
            [.obenLinks, .vorneOben, .obenRechts, .untenLinks, .vorneUnten, .untenRechts]
        )
        XCTAssertTrue(schedule.zones.allSatisfy { $0.duration == 30 })
        XCTAssertEqual(BrushMode.threeMinutes.totalDuration, 180)
        XCTAssertEqual(BrushMode.threeMinutes.zoneIDs.count, 6)
    }

    // S2
    func testTwoMinuteModeHasFourZonesOfThirtySeconds() {
        let schedule = BrushSchedule.standardTwoMinutes
        XCTAssertEqual(schedule.count, 4)
        XCTAssertEqual(schedule.totalDuration, 120)
        XCTAssertEqual(
            schedule.zones.map(\.id),
            [.obenLinks, .obenRechts, .untenLinks, .untenRechts]
        )
        XCTAssertTrue(schedule.zones.allSatisfy { $0.duration == 30 })
        XCTAssertEqual(BrushMode.twoMinutes.totalDuration, 120)
        XCTAssertEqual(BrushMode.twoMinutes.zoneIDs.count, 4)
    }

    // S3
    func testCustomZoneDurationForUITests() {
        let schedule = BrushSchedule(mode: .threeMinutes, zoneDuration: 0.5)
        XCTAssertEqual(schedule.count, 6)
        XCTAssertEqual(schedule.totalDuration, 3, accuracy: 0.0001)
        XCTAssertTrue(schedule.zones.allSatisfy { $0.duration == 0.5 })
    }

    // S4
    func testZoneIndexBoundaries() {
        let schedule = BrushSchedule.standardThreeMinutes
        XCTAssertEqual(schedule.zoneIndex(at: 0), 0)
        XCTAssertEqual(schedule.zoneIndex(at: 29.99), 0)
        XCTAssertEqual(schedule.zoneIndex(at: 30), 1)
        XCTAssertEqual(schedule.zoneIndex(at: 59.99), 1)
        XCTAssertEqual(schedule.zoneIndex(at: 60), 2)
        XCTAssertEqual(schedule.zoneIndex(at: 90), 3)
        XCTAssertEqual(schedule.zoneIndex(at: 120), 4)
        XCTAssertEqual(schedule.zoneIndex(at: 150), 5)
        XCTAssertEqual(schedule.zoneIndex(at: 179.99), 5)
        XCTAssertEqual(schedule.zoneIndex(at: 180), 5)
    }

    // S5
    func testZoneIndexClampsNegativeAndOversizedValues() {
        let schedule = BrushSchedule.standardTwoMinutes
        XCTAssertEqual(schedule.zoneIndex(at: -5), 0)
        XCTAssertEqual(schedule.zoneIndex(at: 120), 3)
        XCTAssertEqual(schedule.zoneIndex(at: 9_999), 3)
        XCTAssertEqual(schedule.zone(at: 999).id, .untenRechts)
    }

    // S6
    func testStartTimesOfZones() {
        let schedule = BrushSchedule.standardThreeMinutes
        for (index, _) in schedule.zones.enumerated() {
            XCTAssertEqual(schedule.startTime(ofZoneAt: index), Double(index) * 30)
        }
        XCTAssertEqual(schedule.startTime(ofZoneAt: 0), 0)
        XCTAssertEqual(schedule.startTime(ofZoneAt: 5), 150)
    }

    func testZoneDurationsAreClampedToPositiveValues() {
        let zone = BrushZone(id: .vorneOben, duration: 0)
        XCTAssertEqual(zone.duration, 0.1)
        let negative = BrushZone(id: .vorneUnten, duration: -10)
        XCTAssertEqual(negative.duration, 0.1)
    }
}
