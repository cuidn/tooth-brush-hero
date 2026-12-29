import BrushCore
import XCTest

@testable import ToothBrushHero

@MainActor
final class ProgressRepositoryTests: XCTestCase {

    private func makeRepository(
        progress: AppProgress = AppProgress(),
        store: FakeStore = FakeStore(),
        clock: FakeClock = FakeClock(),
        options: LaunchOptions = LaunchOptions()
    ) -> ProgressRepository {
        store.stored = progress
        return ProgressRepository(store: store, clock: clock, options: options)
    }

    func testLoadFailureStartsFreshWithWarning() {
        let store = FakeStore()
        store.loadError = TestError.loadFailed
        let repository = ProgressRepository(store: store, clock: FakeClock(), options: LaunchOptions())

        XCTAssertEqual(store.loadCount, 1)
        XCTAssertEqual(repository.rewards, RewardState())
        XCTAssertEqual(repository.storageWarning, Strings.loadWarning)
    }

    func testSaveFailureSetsWarningOnce() {
        let store = FakeStore()
        let repository = makeRepository(store: store)
        store.saveError = TestError.saveFailed

        repository.mode = .twoMinutes
        repository.persist()
        XCTAssertEqual(repository.storageWarning, Strings.saveWarning)

        repository.mode = .threeMinutes
        repository.persist()
        XCTAssertEqual(repository.storageWarning, Strings.saveWarning)
    }

    func testResetClearsSlicesAndStore() {
        var progress = AppProgress()
        progress.rewards.coins = 9
        progress.settings.mode = .twoMinutes
        progress.parentGate.failedAttempts = 4
        progress.onboardingCompleted = true
        let store = FakeStore()
        let repository = makeRepository(progress: progress, store: store)

        repository.reset()
        XCTAssertEqual(store.resetCount, 1)
        XCTAssertEqual(repository.rewards, RewardState())
        XCTAssertEqual(repository.mode, AppSettings().mode)
        XCTAssertEqual(repository.parentGate, ParentGateGuard())
        XCTAssertFalse(repository.onboardingCompleted)
        XCTAssertNil(repository.storageWarning)
    }

    func testDebugHooksSeedProgressAndSkipOnboardingWithoutSaving() {
        var options = LaunchOptions()
        options.seedWardrobe = true
        options.skipOnboarding = true
        let store = FakeStore()
        let repository = makeRepository(store: store, options: options)

        XCTAssertEqual(repository.rewards.coins, 30)
        XCTAssertEqual(repository.rewards.completedSessions, 30)
        XCTAssertEqual(repository.rewards.bestStreak, 14)
        XCTAssertEqual(repository.rewards.unlockedBadges, Set(BadgeID.allCases))
        XCTAssertTrue(repository.onboardingCompleted)
        XCTAssertEqual(store.saveCount, 0)
    }

    func testExpiredActiveSessionIsDiscardedAndSavedOnce() {
        let clock = FakeClock()
        var progress = AppProgress()
        progress.activeSession = ActiveSessionRecord(
            schedule: BrushSchedule(mode: .threeMinutes, zoneDuration: 10),
            elapsed: 30,
            savedAt: clock.now.addingTimeInterval(-3 * 60 * 60)
        )
        let store = FakeStore()
        let repository = makeRepository(progress: progress, store: store, clock: clock)

        XCTAssertNil(repository.activeSession)
        XCTAssertEqual(store.saveCount, 1)
        XCTAssertNil(store.stored.activeSession)
    }

    func testFreshActiveSessionIsNotRewrittenOnLaunch() {
        let clock = FakeClock()
        var progress = AppProgress()
        progress.activeSession = ActiveSessionRecord(
            schedule: BrushSchedule(mode: .threeMinutes, zoneDuration: 10),
            elapsed: 30,
            savedAt: clock.now.addingTimeInterval(-300)
        )
        let store = FakeStore()
        let repository = makeRepository(progress: progress, store: store, clock: clock)

        XCTAssertNotNil(repository.activeSession)
        XCTAssertEqual(store.saveCount, 0)
    }

    func testPersistWritesEverySlice() {
        let store = FakeStore()
        let repository = makeRepository(store: store)
        repository.rewards.coins = 7
        repository.mode = .twoMinutes
        repository.voiceEnabled = false
        repository.soundEnabled = false
        repository.musicEnabled = false
        repository.rebrushReminder = true
        repository.onboardingCompleted = true
        repository.outfit.head = .laurel
        repository.workshop = WorkshopState(placements: [
            MosaicPlacement(badge: .ersteBuerste, x: 0.5, y: 0.5)
        ])

        repository.persist()

        XCTAssertEqual(store.saveCount, 1)
        XCTAssertEqual(store.stored.rewards.coins, 7)
        XCTAssertEqual(store.stored.settings.mode, .twoMinutes)
        XCTAssertFalse(store.stored.settings.voiceEnabled)
        XCTAssertTrue(store.stored.settings.rebrushReminder)
        XCTAssertTrue(store.stored.onboardingCompleted)
        XCTAssertEqual(store.stored.outfit.head, .laurel)
        XCTAssertEqual(store.stored.workshop.placements.count, 1)
    }
}
