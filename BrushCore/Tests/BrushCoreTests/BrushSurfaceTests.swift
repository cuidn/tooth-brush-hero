import XCTest

@testable import BrushCore

/// Outer / inner / chewing guidance inside each brushing area (#6).
final class BrushSurfaceTests: XCTestCase {
    private let base: TimeInterval = 1_700_000_000

    func testSideAreasUseThreeSurfacesAndFrontAreasTwo() {
        for zone in [ZoneID.obenLinks, .obenRechts, .untenLinks, .untenRechts] {
            XCTAssertEqual(zone.surfaces, [.outer, .inner, .chewing], "\(zone)")
        }
        for zone in [ZoneID.vorneOben, .vorneUnten] {
            XCTAssertEqual(zone.surfaces, [.outer, .inner], "\(zone) has no chewing surface")
        }
    }

    func testEveryAreaStartsWithTheOutsideAndEveryZoneIDHasSurfaces() {
        for zone in ZoneID.allCases {
            XCTAssertEqual(zone.surfaces.first, .outer)
            XCTAssertFalse(zone.surfaces.isEmpty)
        }
    }

    func testSideAreaSplitsIntoThirdsWithBoundariesBelongingToTheNextStep() {
        let zone = BrushZone(id: .obenLinks, duration: 30)
        XCTAssertEqual(zone.surfaceIndex(atZoneElapsed: 0), 0)
        XCTAssertEqual(zone.surfaceIndex(atZoneElapsed: 9.99), 0)
        XCTAssertEqual(zone.surfaceIndex(atZoneElapsed: 10), 1)
        XCTAssertEqual(zone.surfaceIndex(atZoneElapsed: 19.99), 1)
        XCTAssertEqual(zone.surfaceIndex(atZoneElapsed: 20), 2)
        XCTAssertEqual(zone.surfaceIndex(atZoneElapsed: 30), 2, "end of the area clamps to the last step")
        XCTAssertEqual(zone.surface(atZoneElapsed: 15), .inner)
    }

    func testFrontAreaSplitsIntoHalves() {
        let zone = BrushZone(id: .vorneOben, duration: 30)
        XCTAssertEqual(zone.surface(atZoneElapsed: 14.99), .outer)
        XCTAssertEqual(zone.surface(atZoneElapsed: 15), .inner)
        XCTAssertEqual(zone.surface(atZoneElapsed: 30), .inner)
    }

    func testOutOfRangeValuesClamp() {
        let zone = BrushZone(id: .untenRechts, duration: 30)
        XCTAssertEqual(zone.surfaceIndex(atZoneElapsed: -5), 0)
        XCTAssertEqual(zone.surfaceIndex(atZoneElapsed: 500), 2)
        XCTAssertEqual(zone.surfaceIndex(atZoneElapsed: .nan), 0)
    }

    func testShortUITestZonesScaleProportionally() {
        let zone = BrushZone(id: .obenRechts, duration: 3)
        XCTAssertEqual(zone.surface(atZoneElapsed: 0.5), .outer)
        XCTAssertEqual(zone.surface(atZoneElapsed: 1.5), .inner)
        XCTAssertEqual(zone.surface(atZoneElapsed: 2.5), .chewing)
    }

    func testSnapshotCarriesTheCurrentSurface() {
        let session = BrushSession(schedule: .standardThreeMinutes, now: base)
        let first = session.snapshot(at: base + 1)
        XCTAssertEqual(first.zone.id, .obenLinks)
        XCTAssertEqual(first.surface, .outer)
        XCTAssertEqual(first.surfaceIndex, 0)
        XCTAssertEqual(first.surfaceCount, 3)

        let chewing = session.snapshot(at: base + 25)
        XCTAssertEqual(chewing.surface, .chewing)
        XCTAssertEqual(chewing.surfaceIndex, 2)

        // 30 s: the next area (front, top) starts again with the outside.
        let nextZone = session.snapshot(at: base + 30)
        XCTAssertEqual(nextZone.zone.id, .vorneOben)
        XCTAssertEqual(nextZone.surface, .outer)
        XCTAssertEqual(nextZone.surfaceCount, 2)
    }

    func testSurfaceStopsAdvancingWhilePausedAndAfterRestore() {
        var session = BrushSession(schedule: .standardThreeMinutes, now: base)
        session.pause(now: base + 12)
        XCTAssertEqual(session.snapshot(at: base + 100).surface, .inner)
        session.resume(now: base + 100)
        XCTAssertEqual(session.snapshot(at: base + 100 + 7).surface, .inner)
        XCTAssertEqual(session.snapshot(at: base + 100 + 8).surface, .chewing)

        let restored = BrushSession(
            schedule: .standardThreeMinutes,
            restoringElapsed: 22,
            now: base
        )
        XCTAssertEqual(restored?.snapshot(at: base).surface, .chewing)
    }

    func testFinishedSessionKeepsTheLastSurface() {
        let session = BrushSession(schedule: .standardThreeMinutes, now: base)
        let snapshot = session.snapshot(at: base + 500)
        XCTAssertEqual(snapshot.state, .finished)
        XCTAssertEqual(snapshot.zone.id, .untenRechts)
        XCTAssertEqual(snapshot.surface, .chewing)
    }

    func testTwoMinuteModeUsesOnlySideAreas() {
        let schedule = BrushSchedule.standardTwoMinutes
        for zone in schedule.zones {
            XCTAssertEqual(zone.id.surfaces.count, 3)
        }
    }
}
