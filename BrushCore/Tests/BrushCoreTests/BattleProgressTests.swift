import XCTest

@testable import BrushCore

final class BattleProgressTests: XCTestCase {
    private let base: TimeInterval = 1_700_000_000

    private func snapshot(
        schedule: BrushSchedule = .standardThreeMinutes,
        at seconds: TimeInterval,
        pausedAt pauseTime: TimeInterval? = nil,
        finished: Bool = false
    ) -> SessionSnapshot {
        var session = BrushSession(schedule: schedule, now: base)
        if let pauseTime {
            session.pause(now: base + pauseTime)
        }
        if finished {
            session.finishIfDue(at: base + seconds)
        }
        return session.snapshot(at: base + seconds)
    }

    // B1
    func testInitialStateHasFirstGateActive() {
        let battle = BattleProgress(snapshot: snapshot(at: 0))
        XCTAssertEqual(battle.gateCount, 6)
        XCTAssertEqual(battle.activeGateNumber, 1)
        XCTAssertEqual(battle.conqueredCount, 0)
        XCTAssertEqual(battle.remainingCount, 6)
        XCTAssertFalse(battle.isLastGate)
        XCTAssertFalse(battle.isVictory)
        XCTAssertEqual(battle.state(ofGateAt: 0), .active)
        for index in 1..<6 {
            XCTAssertEqual(battle.state(ofGateAt: index), .waiting)
        }
    }

    // B2
    func testProgressAfterTwoGates() {
        // 45 s into a 3-minute session: gate 1 is done, gate 2 is active.
        let battle = BattleProgress(snapshot: snapshot(at: 45))
        XCTAssertEqual(battle.gateCount, 6)
        XCTAssertEqual(battle.activeGateNumber, 2)
        XCTAssertEqual(battle.conqueredCount, 1)
        XCTAssertEqual(battle.remainingCount, 5)
        XCTAssertFalse(battle.isLastGate)
        XCTAssertFalse(battle.isVictory)
        XCTAssertEqual(battle.state(ofGateAt: 0), .conquered)
        XCTAssertEqual(battle.state(ofGateAt: 1), .active)
        for index in 2..<6 {
            XCTAssertEqual(battle.state(ofGateAt: index), .waiting)
        }
    }

    // B3
    func testPausedSessionKeepsActiveGate() {
        // Paused at 20 s, queried at 100 s: the session has not advanced.
        let battle = BattleProgress(snapshot: snapshot(at: 100, pausedAt: 20))
        XCTAssertEqual(battle.activeGateNumber, 1)
        XCTAssertEqual(battle.conqueredCount, 0)
        XCTAssertEqual(battle.remainingCount, 6)
        XCTAssertFalse(battle.isFinished)
        XCTAssertFalse(battle.isVictory)
        XCTAssertEqual(battle.state(ofGateAt: 0), .active)

        // Paused during the second gate.
        let second = BattleProgress(snapshot: snapshot(at: 100, pausedAt: 45))
        XCTAssertEqual(second.activeGateNumber, 2)
        XCTAssertEqual(second.conqueredCount, 1)
        XCTAssertEqual(second.state(ofGateAt: 0), .conquered)
        XCTAssertEqual(second.state(ofGateAt: 1), .active)
    }

    // B4
    func testLastGateIsFlagged() {
        let battle = BattleProgress(snapshot: snapshot(at: 150))
        XCTAssertEqual(battle.activeGateNumber, 6)
        XCTAssertEqual(battle.conqueredCount, 5)
        XCTAssertEqual(battle.remainingCount, 1)
        XCTAssertTrue(battle.isLastGate)
        XCTAssertFalse(battle.isVictory)
        XCTAssertEqual(battle.state(ofGateAt: 5), .active)
        XCTAssertEqual(battle.state(ofGateAt: 4), .conquered)

        // Just before the end the last gate is still active and unfinished.
        let almost = BattleProgress(snapshot: snapshot(at: 179.9))
        XCTAssertTrue(almost.isLastGate)
        XCTAssertFalse(almost.isVictory)
        XCTAssertEqual(almost.remainingCount, 1)
    }

    // B5
    func testFinishedSessionIsVictoryWithAllGatesConquered() {
        let battle = BattleProgress(snapshot: snapshot(at: 180, finished: true))
        XCTAssertEqual(battle.gateCount, 6)
        XCTAssertEqual(battle.activeGateNumber, 6)
        XCTAssertEqual(battle.conqueredCount, 6)
        XCTAssertEqual(battle.remainingCount, 0)
        XCTAssertTrue(battle.isLastGate)
        XCTAssertTrue(battle.isVictory)
        XCTAssertTrue(battle.isFinished)
        for index in 0..<6 {
            XCTAssertEqual(battle.state(ofGateAt: index), .conquered)
        }
    }

    // B6
    func testTwoMinuteScheduleHasFourGates() {
        let battle = BattleProgress(
            snapshot: snapshot(schedule: .standardTwoMinutes, at: 75)
        )
        XCTAssertEqual(battle.gateCount, 4)
        XCTAssertEqual(battle.activeGateNumber, 3)
        XCTAssertEqual(battle.conqueredCount, 2)
        XCTAssertEqual(battle.remainingCount, 2)
        XCTAssertFalse(battle.isLastGate)
        XCTAssertEqual(battle.state(ofGateAt: 0), .conquered)
        XCTAssertEqual(battle.state(ofGateAt: 1), .conquered)
        XCTAssertEqual(battle.state(ofGateAt: 2), .active)
        XCTAssertEqual(battle.state(ofGateAt: 3), .waiting)
    }

    // B7
    func testOutOfRangeGateIndexIsWaiting() {
        let battle = BattleProgress(snapshot: snapshot(at: 45))
        XCTAssertEqual(battle.state(ofGateAt: -1), .waiting)
        XCTAssertEqual(battle.state(ofGateAt: 6), .waiting)
        XCTAssertEqual(battle.state(ofGateAt: 99), .waiting)
    }

    // B9: the gradual mosaic reveal follows the progress inside the active gate (#39).
    func testActiveGateProgressTracksTheCurrentGate() {
        XCTAssertEqual(BattleProgress(snapshot: snapshot(at: 0)).activeGateProgress, 0, accuracy: 0.001)
        XCTAssertEqual(BattleProgress(snapshot: snapshot(at: 15)).activeGateProgress, 0.5, accuracy: 0.001)
        // 45 s = 15 s into the second 30 s gate.
        let second = BattleProgress(snapshot: snapshot(at: 45))
        XCTAssertEqual(second.activeGateNumber, 2)
        XCTAssertEqual(second.activeGateProgress, 0.5, accuracy: 0.001)
    }

    func testActiveGateProgressIsOneWhenFinished() {
        let battle = BattleProgress(snapshot: snapshot(at: 180, finished: true))
        XCTAssertEqual(battle.activeGateProgress, 1)
    }

    func testActiveGateProgressHoldsWhilePaused() {
        let battle = BattleProgress(snapshot: snapshot(at: 100, pausedAt: 10))
        XCTAssertEqual(battle.activeGateNumber, 1)
        XCTAssertEqual(battle.activeGateProgress, 10.0 / 30.0, accuracy: 0.001)
    }

    // B8
    func testFinishedTwoMinuteSession() {
        let battle = BattleProgress(
            snapshot: snapshot(schedule: .standardTwoMinutes, at: 120, finished: true)
        )
        XCTAssertEqual(battle.gateCount, 4)
        XCTAssertEqual(battle.activeGateNumber, 4)
        XCTAssertEqual(battle.conqueredCount, 4)
        XCTAssertEqual(battle.remainingCount, 0)
        XCTAssertTrue(battle.isLastGate)
        XCTAssertTrue(battle.isVictory)
        for index in 0..<4 {
            XCTAssertEqual(battle.state(ofGateAt: index), .conquered)
        }
    }

    func testBattleProgressDerivesFromShortenedSchedule() {
        // UI tests use 0.5 s per zone: 6 zones = 3 s total.
        let schedule = BrushSchedule(mode: .threeMinutes, zoneDuration: 0.5)
        let running = BattleProgress(snapshot: snapshot(schedule: schedule, at: 1.2))
        XCTAssertEqual(running.gateCount, 6)
        XCTAssertEqual(running.activeGateNumber, 3)
        XCTAssertEqual(running.conqueredCount, 2)
        XCTAssertEqual(running.remainingCount, 4)

        let finished = BattleProgress(snapshot: snapshot(schedule: schedule, at: 3, finished: true))
        XCTAssertTrue(finished.isVictory)
        XCTAssertEqual(finished.conqueredCount, 6)
    }
}
