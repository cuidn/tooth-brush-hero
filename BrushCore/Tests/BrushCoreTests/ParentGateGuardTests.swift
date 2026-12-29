import XCTest

@testable import BrushCore

final class ParentGateGuardTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_700_000_000)

    // PG1
    func testLockoutStartsOnThirdFailure() {
        var guardState = ParentGateGuard()
        XCTAssertEqual(guardState.registerFailure(at: t0), 0)
        XCTAssertFalse(guardState.isLocked(at: t0))
        XCTAssertEqual(guardState.registerFailure(at: t0), 0)
        XCTAssertFalse(guardState.isLocked(at: t0))

        XCTAssertEqual(guardState.registerFailure(at: t0), 30)
        XCTAssertTrue(guardState.isLocked(at: t0))
        XCTAssertEqual(guardState.remainingLockout(at: t0), 30, accuracy: 0.001)
        XCTAssertEqual(guardState.remainingLockout(at: t0.addingTimeInterval(10)), 20, accuracy: 0.001)
        XCTAssertFalse(guardState.isLocked(at: t0.addingTimeInterval(30)))
        XCTAssertEqual(guardState.remainingLockout(at: t0.addingTimeInterval(31)), 0)
        XCTAssertEqual(guardState.failedAttempts, 3)
    }

    // PG2
    func testLockoutEscalatesAfterFurtherFailures() {
        var guardState = ParentGateGuard()
        for _ in 0..<3 { guardState.registerFailure(at: t0) }
        XCTAssertEqual(guardState.remainingLockout(at: t0), 30, accuracy: 0.001)

        // Failure 4 (after the first lockout would expire) -> 60 s.
        let t1 = t0.addingTimeInterval(30)
        XCTAssertEqual(guardState.registerFailure(at: t1), 60)
        XCTAssertEqual(guardState.remainingLockout(at: t1), 60, accuracy: 0.001)

        // Failure 5 -> 300 s, and 6+ stays at 300 s.
        let t2 = t1.addingTimeInterval(60)
        XCTAssertEqual(guardState.registerFailure(at: t2), 300)
        let t3 = t2.addingTimeInterval(300)
        XCTAssertEqual(guardState.registerFailure(at: t3), 300)
        XCTAssertEqual(guardState.failedAttempts, 6)
    }

    // PG3
    func testSuccessResetsFailuresAndLockout() {
        var guardState = ParentGateGuard()
        guardState.registerFailure(at: t0)
        guardState.registerFailure(at: t0)
        guardState.registerFailure(at: t0)
        XCTAssertTrue(guardState.isLocked(at: t0))

        guardState.registerSuccess()
        XCTAssertEqual(guardState, ParentGateGuard())
        XCTAssertFalse(guardState.isLocked(at: t0))

        // The next wrong answer is failure 1 again: no lockout.
        XCTAssertEqual(guardState.registerFailure(at: t0), 0)
        XCTAssertEqual(guardState.failedAttempts, 1)
    }

    // PG4
    func testRemainingLockoutHandlesClockChanges() {
        var guardState = ParentGateGuard()
        for _ in 0..<3 { guardState.registerFailure(at: t0) }
        // A clock that jumps backwards shows more than the original 30 s;
        // it never reports "unlocked" early.
        let earlier = t0.addingTimeInterval(-3600)
        XCTAssertEqual(guardState.remainingLockout(at: earlier), 3630, accuracy: 0.001)
        XCTAssertTrue(guardState.isLocked(at: earlier))
    }

    // PG5
    func testGuardPersistsWithProgressAndResets() throws {
        let suiteName = "ParentGateGuardTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsProgressStore(defaults: defaults)

        var progress = AppProgress()
        let lock = progress.parentGate.registerFailure(at: t0)
        progress.parentGate.registerFailure(at: t0)
        XCTAssertEqual(lock, 0)
        XCTAssertEqual(progress.parentGate.registerFailure(at: t0), 30)
        try store.save(progress)

        let loaded = try store.load()
        XCTAssertEqual(loaded.parentGate.failedAttempts, 3)
        XCTAssertEqual(loaded.parentGate.lockedUntil, t0.addingTimeInterval(30))
        XCTAssertTrue(loaded.parentGate.isLocked(at: t0.addingTimeInterval(29)))

        store.reset()
        XCTAssertEqual(try store.load().parentGate, ParentGateGuard())
    }

    // PG6
    func testLegacySaveWithoutGuardDecodesToDefault() throws {
        let json = Data(#"{"schemaVersion": 2, "rewards": {"coins": 1}}"#.utf8)
        let decoded = try JSONDecoder().decode(AppProgress.self, from: json)
        XCTAssertEqual(decoded.parentGate, ParentGateGuard())
        XCTAssertEqual(decoded.rewards.coins, 1)

        // A wrong type for parentGate falls back instead of failing the save.
        let badType = Data(#"{"parentGate": "oops"}"#.utf8)
        let decodedBad = try JSONDecoder().decode(AppProgress.self, from: badType)
        XCTAssertEqual(decodedBad.parentGate, ParentGateGuard())
    }

    // PG7
    func testGuardCodableRoundTrip() throws {
        let guardState = ParentGateGuard(failedAttempts: 4, lockedUntil: t0.addingTimeInterval(60))
        let data = try JSONEncoder().encode(guardState)
        let decoded = try JSONDecoder().decode(ParentGateGuard.self, from: data)
        XCTAssertEqual(decoded, guardState)
        XCTAssertEqual(decoded.remainingLockout(at: t0), 60, accuracy: 0.001)
    }
}
