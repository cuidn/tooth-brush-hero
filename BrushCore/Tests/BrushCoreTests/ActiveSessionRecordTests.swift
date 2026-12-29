import XCTest

@testable import BrushCore

/// Tests for the persisted "session in progress" record (#8).
final class ActiveSessionRecordTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func makeRecord(
        elapsed: TimeInterval = 75,
        savedAt: Date? = nil,
        schedule: BrushSchedule = .standardThreeMinutes
    ) -> ActiveSessionRecord {
        ActiveSessionRecord(schedule: schedule, elapsed: elapsed, savedAt: savedAt ?? now)
    }

    // R1
    func testFreshRecordIsRestorable() {
        let record = makeRecord()
        XCTAssertTrue(record.isRestorable(at: now))
        XCTAssertTrue(record.isRestorable(at: now.addingTimeInterval(ActiveSessionRecord.restoreWindow)))
        XCTAssertTrue(
            record.isRestorable(at: now.addingTimeInterval(-ActiveSessionRecord.futureSkewTolerance)),
            "Small negative clock skew should not discard the session"
        )
    }

    // R2
    func testExpiredOrFarFutureRecordIsNotRestorable() {
        let record = makeRecord()
        XCTAssertFalse(record.isRestorable(at: now.addingTimeInterval(ActiveSessionRecord.restoreWindow + 1)))
        XCTAssertFalse(record.isRestorable(at: now.addingTimeInterval(-ActiveSessionRecord.futureSkewTolerance - 1)))
    }

    // R3
    func testInvalidElapsedValuesAreNotRestorable() {
        XCTAssertFalse(makeRecord(elapsed: 0).isRestorable(at: now))
        XCTAssertFalse(makeRecord(elapsed: -5).isRestorable(at: now))
        XCTAssertFalse(makeRecord(elapsed: .nan).isRestorable(at: now))
        XCTAssertFalse(makeRecord(elapsed: .infinity).isRestorable(at: now))
        XCTAssertFalse(makeRecord(elapsed: 180).isRestorable(at: now))
        XCTAssertFalse(makeRecord(elapsed: 181).isRestorable(at: now))
    }

    // R4
    func testRecordRoundTripsThroughCodableIncludingCustomZoneDuration() throws {
        let schedule = BrushSchedule(mode: .twoMinutes, zoneDuration: 1.5)
        let original = makeRecord(elapsed: 2.25, schedule: schedule)
        let data = try JSONEncoder().encode(original)
        let decoded = try JSONDecoder().decode(ActiveSessionRecord.self, from: data)
        XCTAssertEqual(decoded, original)
        XCTAssertEqual(decoded.schedule, schedule)
        XCTAssertEqual(decoded.schedule.totalDuration, 6.0, accuracy: 0.0001)
    }

    // R5
    func testMakeSessionStartsPausedAtTheRestoredElapsedTime() {
        let record = makeRecord(elapsed: 75)
        let session = record.makeSession(now: 500)
        XCTAssertNotNil(session)

        let snapshot = session?.snapshot(at: 500)
        XCTAssertEqual(snapshot?.state, .paused)
        XCTAssertEqual(snapshot?.elapsed ?? -1, 75, accuracy: 0.0001)
        XCTAssertEqual(snapshot?.remaining ?? -1, 105, accuracy: 0.0001)
        XCTAssertEqual(snapshot?.zoneIndex, 2)

        XCTAssertNil(makeRecord(elapsed: 180).makeSession(now: 500))
        XCTAssertNil(makeRecord(elapsed: 0).makeSession(now: 500))
    }

    // R6
    func testActiveSessionRoundTripsInsideAppProgress() throws {
        var progress = AppProgress()
        progress.activeSession = makeRecord(elapsed: 33)
        let data = try JSONEncoder().encode(progress)
        let decoded = try JSONDecoder().decode(AppProgress.self, from: data)
        XCTAssertEqual(decoded, progress)
        XCTAssertEqual(decoded.activeSession?.elapsed, 33)
    }

    // R7
    func testLegacySaveWithoutActiveSessionDecodesToNil() throws {
        let json = """
            {"schemaVersion": 2, "rewards": {"coins": 2}, "settings": {"mode": "twoMinutes"}}
            """
        let decoded = try JSONDecoder().decode(AppProgress.self, from: Data(json.utf8))
        XCTAssertNil(decoded.activeSession)
        XCTAssertEqual(decoded.rewards.coins, 2)

        // A malformed record is ignored instead of invalidating the save.
        let broken = """
            {"schemaVersion": 2, "activeSession": {"schedule": {"zones": []}, "elapsed": 10, "savedAt": 0}}
            """
        let decodedBroken = try JSONDecoder().decode(AppProgress.self, from: Data(broken.utf8))
        XCTAssertNil(decodedBroken.activeSession)
    }

    // R8
    func testInvalidZoneDurationFallsBackToThirtySeconds() throws {
        let json = """
            {"zones": [{"id": "obenLinks", "duration": -5}, {"id": "untenRechts", "duration": 0}]}
            """
        let schedule = try JSONDecoder().decode(BrushSchedule.self, from: Data(json.utf8))
        XCTAssertEqual(schedule.zones.map(\.duration), [30, 30])
    }
}
