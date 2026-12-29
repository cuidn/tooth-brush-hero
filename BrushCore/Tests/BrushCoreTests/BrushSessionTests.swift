import XCTest
@testable import BrushCore

final class BrushSessionTests: XCTestCase {
    private let base: TimeInterval = 1_700_000_000

    private func at(_ seconds: TimeInterval) -> TimeInterval {
        base + seconds
    }

    // SS1
    func testInitialSnapshot() {
        let session = BrushSession(schedule: .standardThreeMinutes, now: base)
        XCTAssertEqual(session.state, .running)
        let snapshot = session.snapshot(at: base)
        XCTAssertEqual(snapshot.state, .running)
        XCTAssertEqual(snapshot.elapsed, 0)
        XCTAssertEqual(snapshot.remaining, 180)
        XCTAssertEqual(snapshot.total, 180)
        XCTAssertEqual(snapshot.progress, 0)
        XCTAssertEqual(snapshot.zoneIndex, 0)
        XCTAssertEqual(snapshot.zoneCount, 6)
        XCTAssertEqual(snapshot.zone.id, .obenLinks)
        XCTAssertEqual(snapshot.zoneRemaining, 30)
        XCTAssertEqual(snapshot.zoneProgress, 0)
    }

    // SS2
    func testSnapshotDuringSecondZone() {
        let session = BrushSession(schedule: .standardThreeMinutes, now: base)
        let snapshot = session.snapshot(at: at(45))
        XCTAssertEqual(snapshot.elapsed, 45)
        XCTAssertEqual(snapshot.remaining, 135)
        XCTAssertEqual(snapshot.progress, 0.25, accuracy: 0.0001)
        XCTAssertEqual(snapshot.zoneIndex, 1)
        XCTAssertEqual(snapshot.zone.id, .vorneOben)
        XCTAssertEqual(snapshot.zoneRemaining, 15)
        XCTAssertEqual(snapshot.zoneProgress, 0.5, accuracy: 0.0001)
    }

    // SS3
    func testPauseFreezesElapsedTime() {
        var session = BrushSession(schedule: .standardThreeMinutes, now: base)
        session.pause(now: at(20))
        XCTAssertEqual(session.state, .paused)
        XCTAssertEqual(session.elapsed(at: at(100)), 20)
        XCTAssertEqual(session.remaining(at: at(100)), 160)
        let snapshot = session.snapshot(at: at(100))
        XCTAssertEqual(snapshot.state, .paused)
        XCTAssertEqual(snapshot.elapsed, 20)
        XCTAssertEqual(snapshot.zoneIndex, 0)
    }

    // SS4
    func testResumeSubtractsPausedDuration() {
        var session = BrushSession(schedule: .standardThreeMinutes, now: base)
        session.pause(now: at(20))
        session.resume(now: at(100))
        XCTAssertEqual(session.state, .running)
        XCTAssertEqual(session.elapsed(at: at(110)), 30, accuracy: 0.0001)
        XCTAssertEqual(session.snapshot(at: at(110)).remaining, 150, accuracy: 0.0001)
    }

    // SS5
    func testZoneDoesNotChangeWhilePaused() {
        var session = BrushSession(schedule: .standardThreeMinutes, now: base)
        session.pause(now: at(20))
        XCTAssertEqual(session.snapshot(at: at(200)).zoneIndex, 0)
        XCTAssertEqual(session.state, .paused)
    }

    // SS6
    func testFinishAtTotalDuration() {
        var session = BrushSession(schedule: .standardThreeMinutes, now: base)
        XCTAssertTrue(session.finishIfDue(at: at(180)))
        XCTAssertEqual(session.state, .finished)
        let snapshot = session.snapshot(at: at(180))
        XCTAssertEqual(snapshot.state, .finished)
        XCTAssertEqual(snapshot.elapsed, 180)
        XCTAssertEqual(snapshot.remaining, 0)
        XCTAssertEqual(snapshot.progress, 1)
        XCTAssertEqual(snapshot.zoneIndex, 5)
        XCTAssertEqual(snapshot.zone.id, .untenRechts)
        XCTAssertEqual(snapshot.zoneRemaining, 0)
    }

    // SS7
    func testFinishIsReportedOnlyOnce() {
        var session = BrushSession(schedule: .standardThreeMinutes, now: base)
        XCTAssertTrue(session.finishIfDue(at: at(180)))
        XCTAssertFalse(session.finishIfDue(at: at(200)))
        XCTAssertFalse(session.finishIfDue(at: at(500)))
    }

    // SS8
    func testDoesNotFinishBeforeTotalDuration() {
        var session = BrushSession(schedule: .standardThreeMinutes, now: base)
        XCTAssertFalse(session.finishIfDue(at: at(179.9)))
        XCTAssertEqual(session.state, .running)
        XCTAssertEqual(session.remaining(at: at(179.9)), 0.1, accuracy: 0.0001)
    }

    // SS9
    func testSnapshotBeyondEndIsClampedAndFinished() {
        let session = BrushSession(schedule: .standardThreeMinutes, now: base)
        let snapshot = session.snapshot(at: at(999))
        XCTAssertEqual(snapshot.state, .finished)
        XCTAssertEqual(snapshot.elapsed, 180)
        XCTAssertEqual(snapshot.remaining, 0)
        XCTAssertEqual(snapshot.progress, 1)
        XCTAssertEqual(snapshot.zoneIndex, 5)
    }

    // SS10
    func testZoneChangesAfterPauseAndResume() {
        var session = BrushSession(schedule: .standardThreeMinutes, now: base)
        session.pause(now: at(29))
        session.resume(now: at(100))
        XCTAssertEqual(session.snapshot(at: at(100)).zoneIndex, 0)
        XCTAssertEqual(session.elapsed(at: at(101)), 30, accuracy: 0.0001)
        XCTAssertEqual(session.snapshot(at: at(101)).zoneIndex, 1)
    }

    // SS11
    func testMultiplePauseResumeCycles() {
        var session = BrushSession(schedule: .standardThreeMinutes, now: base)
        session.pause(now: at(10))
        session.resume(now: at(20))       // +10s paused
        session.pause(now: at(25))
        session.resume(now: at(60))       // +35s paused
        XCTAssertEqual(session.elapsed(at: at(70)), 25, accuracy: 0.0001) // 70 - 45
        XCTAssertEqual(session.state, .running)
    }

    func testPauseAndResumeAreNoOpsInWrongState() {
        var session = BrushSession(schedule: .standardThreeMinutes, now: base)
        session.resume(now: at(10)) // not paused
        XCTAssertEqual(session.state, .running)
        XCTAssertEqual(session.elapsed(at: at(10)), 10)

        session.pause(now: at(20))
        session.pause(now: at(30)) // second pause ignored
        XCTAssertEqual(session.elapsed(at: at(50)), 20)

        // While paused the timer is frozen, so the session cannot finish.
        XCTAssertFalse(session.finishIfDue(at: at(200)))
        XCTAssertEqual(session.state, .paused)

        session.resume(now: at(200)) // 180s were spent paused
        XCTAssertEqual(session.elapsed(at: at(200)), 20)
        XCTAssertTrue(session.finishIfDue(at: at(360))) // 360 - 180 = 180
        session.pause(now: at(370)) // finishing ignores further pauses
        XCTAssertEqual(session.state, .finished)
        XCTAssertEqual(session.elapsed(at: at(370)), 180)
    }

    func testElapsedNeverNegativeWhenClockGoesBackwards() {
        let session = BrushSession(schedule: .standardThreeMinutes, now: base)
        let snapshot = session.snapshot(at: at(-50))
        XCTAssertEqual(snapshot.elapsed, 0)
        XCTAssertEqual(snapshot.state, .running)
    }

    func testTwoMinuteModeScheduleInSnapshot() {
        let session = BrushSession(schedule: .standardTwoMinutes, now: base)
        let snapshot = session.snapshot(at: at(75))
        XCTAssertEqual(snapshot.total, 120)
        XCTAssertEqual(snapshot.zoneCount, 4)
        XCTAssertEqual(snapshot.zoneIndex, 2)
        XCTAssertEqual(snapshot.zone.id, .untenLinks)
        XCTAssertEqual(snapshot.zoneRemaining, 15)
    }

    func testUITestShortScheduleReachesFinished() {
        let schedule = BrushSchedule(mode: .threeMinutes, zoneDuration: 0.5)
        var session = BrushSession(schedule: schedule, now: base)
        XCTAssertEqual(session.snapshot(at: at(1.2)).zoneIndex, 2)
        XCTAssertTrue(session.finishIfDue(at: at(3)))
        XCTAssertEqual(session.state, .finished)
    }

    // SS16
    func testRestoredSessionStartsPausedAtElapsed() {
        let session = BrushSession(schedule: .standardThreeMinutes, restoringElapsed: 75, now: 500)
        XCTAssertNotNil(session)
        let snapshot = session?.snapshot(at: 500)
        XCTAssertEqual(snapshot?.state, .paused)
        XCTAssertEqual(snapshot?.elapsed ?? -1, 75, accuracy: 0.0001)
        XCTAssertEqual(snapshot?.zoneIndex, 2)
    }

    // SS17
    func testRestoredSessionContinuesAfterResumeWithoutCountingTheGap() {
        var session = BrushSession(schedule: .standardThreeMinutes, restoringElapsed: 75, now: 500)!
        // While paused after the restore, time does not advance.
        XCTAssertEqual(session.snapshot(at: 900).elapsed, 75, accuracy: 0.0001)
        session.resume(now: 900) // 400 s pause after restore
        XCTAssertEqual(session.snapshot(at: 903).elapsed, 78, accuracy: 0.0001)
        XCTAssertEqual(session.snapshot(at: 903).remaining, 102, accuracy: 0.0001)
    }

    // SS18
    func testRestoredSessionCanFinishOnlyOnce() {
        var session = BrushSession(schedule: .standardThreeMinutes, restoringElapsed: 179, now: 500)!
        session.resume(now: 500)
        XCTAssertFalse(session.finishIfDue(at: 500.5))
        XCTAssertTrue(session.finishIfDue(at: 501))
        XCTAssertFalse(session.finishIfDue(at: 600))
        XCTAssertEqual(session.state, .finished)
    }

    // SS19
    func testRestoreRejectsInvalidElapsedValues() {
        XCTAssertNil(BrushSession(schedule: .standardThreeMinutes, restoringElapsed: 0, now: 500))
        XCTAssertNil(BrushSession(schedule: .standardThreeMinutes, restoringElapsed: -1, now: 500))
        XCTAssertNil(BrushSession(schedule: .standardThreeMinutes, restoringElapsed: 180, now: 500))
        XCTAssertNil(BrushSession(schedule: .standardThreeMinutes, restoringElapsed: .nan, now: 500))
    }
}
