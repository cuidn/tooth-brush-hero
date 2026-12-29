import XCTest

@testable import ToothBrushHero

/// Audio-session lifecycle tests using the injectable session wrapper (#15).
@MainActor
final class AudioCoordinatorTests: XCTestCase {

    private func makeCoordinator() -> (AudioCoordinator, FakeAudioSession, FakeAudioSessionEvents) {
        let session = FakeAudioSession()
        let events = FakeAudioSessionEvents()
        let coordinator = AudioCoordinator(session: session, events: events)
        return (coordinator, session, events)
    }

    func testActivateConfiguresOnceAndDeactivateNotifiesOthers() {
        let (coordinator, session, _) = makeCoordinator()

        coordinator.activateSession()
        coordinator.activateSession()
        XCTAssertEqual(session.configureCount, 1)
        XCTAssertEqual(session.setActiveCalls.count, 1)
        XCTAssertEqual(session.setActiveCalls.first?.active, true)
        XCTAssertEqual(session.setActiveCalls.first?.notifyOthers, false)

        coordinator.deactivateSession()
        coordinator.deactivateSession()
        XCTAssertEqual(session.setActiveCalls.count, 2)
        XCTAssertEqual(session.setActiveCalls.last?.active, false)
        XCTAssertEqual(session.setActiveCalls.last?.notifyOthers, true)

        // Reactivating uses the already-configured session.
        coordinator.activateSession()
        XCTAssertEqual(session.configureCount, 1)
        XCTAssertEqual(session.setActiveCalls.last?.active, true)
    }

    func testDeactivateWithoutActivationIsANoOp() {
        let (coordinator, session, _) = makeCoordinator()
        coordinator.deactivateSession()
        XCTAssertTrue(session.setActiveCalls.isEmpty)
        XCTAssertEqual(session.configureCount, 0)
    }

    func testActivationFailureCanBeRetried() {
        let (coordinator, session, _) = makeCoordinator()
        session.errorToThrow = TestError.saveFailed

        coordinator.activateSession()
        XCTAssertTrue(session.setActiveCalls.isEmpty)

        session.errorToThrow = nil
        coordinator.activateSession()
        XCTAssertEqual(session.setActiveCalls.count, 1)
        XCTAssertEqual(session.setActiveCalls.first?.active, true)
    }

    func testDeactivationFailureStillMarksTheSessionInactive() {
        let (coordinator, session, _) = makeCoordinator()
        coordinator.activateSession()
        session.errorToThrow = TestError.saveFailed
        coordinator.deactivateSession()  // throws internally, must not crash
        XCTAssertEqual(session.setActiveCalls.count, 1)

        // The session is treated as inactive: the next activation retries.
        session.errorToThrow = nil
        coordinator.activateSession()
        XCTAssertEqual(session.setActiveCalls.count, 2)
        XCTAssertEqual(session.setActiveCalls.last?.active, true)

        coordinator.deactivateSession()
        XCTAssertEqual(session.setActiveCalls.count, 3)
        XCTAssertEqual(session.setActiveCalls.last?.active, false)
        XCTAssertEqual(session.setActiveCalls.last?.notifyOthers, true)
    }

    func testEffectsRespectTheSoundToggle() {
        let (coordinator, session, _) = makeCoordinator()
        coordinator.enabled = false
        coordinator.zoneHorn()
        coordinator.triumph()
        coordinator.coin()
        XCTAssertTrue(session.setActiveCalls.isEmpty)
        XCTAssertEqual(session.configureCount, 0)
    }

    func testMusicDisabledStopsAndIgnoresStart() {
        let (coordinator, session, _) = makeCoordinator()
        XCTAssertTrue(coordinator.musicEnabled)
        coordinator.setMusicEnabled(false)
        XCTAssertFalse(coordinator.musicEnabled)

        coordinator.startMarch()
        coordinator.resumeMarch()
        XCTAssertTrue(session.setActiveCalls.isEmpty)

        // Other controls stay safe without a player.
        coordinator.pauseMarch()
        coordinator.stopMarch()
        coordinator.duckMusic(true)
        coordinator.duckMusic(false)
    }

    func testFreshResumeAttemptsToCreateMarchOnlyWhenEnabled() {
        let session = FakeAudioSession()
        var attempts = 0
        let coordinator = AudioCoordinator(session: session, events: FakeAudioSessionEvents()) {
            attempts += 1
            return nil
        }
        XCTAssertEqual(attempts, 0)
        coordinator.setMusicEnabled(false)
        coordinator.resumeMarch()
        XCTAssertEqual(attempts, 0)
        coordinator.setMusicEnabled(true)
        coordinator.resumeMarch()
        XCTAssertEqual(attempts, 1)
        XCTAssertEqual(session.setActiveCalls.last?.active, true)
    }

    func testInterruptionBeganWithoutMusicMarksSessionInactiveButDoesNotResume() {
        let (coordinator, session, events) = makeCoordinator()
        coordinator.activateSession()
        XCTAssertTrue(session.setActiveCalls.contains { $0.active })

        events.simulateInterruptionBegan()
        // The system deactivated our session; the next activate must retry.
        let callsAfterInterruption = session.setActiveCalls
        coordinator.activateSession()
        XCTAssertEqual(session.setActiveCalls.count, callsAfterInterruption.count + 1)
        XCTAssertEqual(session.setActiveCalls.last?.active, true)

        events.simulateInterruptionEnded(shouldResume: true)
        // No march was playing, so nothing should have resumed.
        XCTAssertEqual(session.setActiveCalls.count, callsAfterInterruption.count + 1)
        coordinator.deactivateSession()
        XCTAssertEqual(session.setActiveCalls.last?.active, false)
    }

    func testOldDeviceUnavailableDoesNotCrashWithoutAPlayer() {
        let (coordinator, session, events) = makeCoordinator()
        events.simulateOldDeviceUnavailable()
        coordinator.pauseMarch()
        coordinator.stopMarch()
        XCTAssertTrue(session.setActiveCalls.isEmpty)
    }
}
