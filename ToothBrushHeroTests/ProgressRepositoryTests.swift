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

        repository.setMode(.twoMinutes)
        repository.persist()
        XCTAssertEqual(repository.storageWarning, Strings.saveWarning)

        repository.setMode(.threeMinutes)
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
        repository.updateRewards { $0.coins = 7 }
        repository.setMode(.twoMinutes)
        repository.setVoiceEnabled(false)
        repository.setSoundEnabled(false)
        repository.setMusicEnabled(false)
        repository.setRebrushReminder(true)
        repository.setPuzzleGridSize(6)
        repository.setOnboardingCompleted(true)
        repository.updateOutfit { $0.head = .laurel }
        repository.updateWorkshop { workshop in
            workshop = WorkshopState(placements: [
                MosaicPlacement(badge: .ersteBuerste, x: 0.5, y: 0.5)
            ])
        }

        repository.persist()

        XCTAssertEqual(store.saveCount, 1)
        XCTAssertEqual(store.stored.rewards.coins, 7)
        XCTAssertEqual(store.stored.settings.mode, .twoMinutes)
        XCTAssertFalse(store.stored.settings.voiceEnabled)
        XCTAssertTrue(store.stored.settings.rebrushReminder)
        XCTAssertEqual(store.stored.settings.puzzleGridSize, 6)
        XCTAssertTrue(store.stored.onboardingCompleted)
        XCTAssertEqual(store.stored.outfit.head, .laurel)
        XCTAssertEqual(store.stored.workshop.placements.count, 1)
    }

    func testSeedPuzzleLastLeavesOnlyTheLastTile() {
        var options = LaunchOptions()
        options.seedPuzzleLast = true
        let store = FakeStore()
        let repository = ProgressRepository(
            store: store, clock: FakeClock(), options: options)

        let puzzle = repository.workshop.puzzle
        XCTAssertEqual(puzzle?.gridSize, 4)
        XCTAssertEqual(puzzle?.tray, [15])
        XCTAssertEqual(puzzle?.board.filter { $0 != nil }.count, 15)
        XCTAssertNil(puzzle?.board[15])
        XCTAssertFalse(puzzle?.isComplete ?? true)
        XCTAssertEqual(store.saveCount, 0, "The seed is not written until the child acts")
    }
}
