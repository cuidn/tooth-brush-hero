import BrushCore
import XCTest

@testable import ToothBrushHero

@MainActor
final class SessionRecoveryStoreTests: XCTestCase {

    private func makeStore(
        progress: AppProgress = AppProgress(),
        clock: FakeClock = FakeClock()
    ) -> (SessionRecoveryStore, FakeStore, FakeClock) {
        let store = FakeStore()
        store.stored = progress
        let repository = ProgressRepository(
            store: store, clock: clock, options: LaunchOptions())
        let recovery = SessionRecoveryStore(repository: repository, clock: clock)
        return (recovery, store, clock)
    }

    private func record(savedAt: Date) -> ActiveSessionRecord {
        ActiveSessionRecord(
            schedule: BrushSchedule(mode: .threeMinutes, zoneDuration: 10),
            elapsed: 30,
            savedAt: savedAt
        )
    }

    func testSetAndClearPersistAndIgnoreNoOps() {
        let (recovery, store, clock) = makeStore()
        let active = record(savedAt: clock.now)

        XCTAssertNil(recovery.restorableSession)
        recovery.setActiveSession(active)
        XCTAssertEqual(recovery.restorableSession, active)
        XCTAssertEqual(store.stored.activeSession, active)
        XCTAssertEqual(store.saveCount, 1)

        recovery.clearActiveSession()
        XCTAssertNil(recovery.restorableSession)
        XCTAssertNil(store.stored.activeSession)
        XCTAssertEqual(store.saveCount, 2)

        recovery.clearActiveSession()
        XCTAssertEqual(store.saveCount, 2)
    }

    func testRestoreWindowExpiresAtRuntime() {
        let (recovery, _, clock) = makeStore()
        recovery.setActiveSession(record(savedAt: clock.now))
        XCTAssertNotNil(recovery.restorableSession)

        clock.advanceWallClock(ActiveSessionRecord.restoreWindow + 1)
        XCTAssertNil(recovery.restorableSession)
    }

    func testClearWithoutPersistingDoesNotSave() {
        let (recovery, store, clock) = makeStore()
        recovery.setActiveSession(record(savedAt: clock.now))
        let saves = store.saveCount

        recovery.clearWithoutPersisting()
        XCTAssertNil(recovery.restorableSession)
        XCTAssertEqual(store.saveCount, saves)
    }
}
