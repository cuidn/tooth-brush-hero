import BrushCore
import XCTest

@testable import ToothBrushHero

@MainActor
final class WorkshopStoreTests: XCTestCase {

    private func makeStore(
        progress: AppProgress = AppProgress(),
        clock: FakeClock = FakeClock()
    ) -> (WorkshopStore, RewardsStore, ProgressRepository, FakeStore, FakeClock) {
        let store = FakeStore()
        store.stored = progress
        let repository = ProgressRepository(
            store: store, clock: clock, options: LaunchOptions())
        let dateContext = AppDateContext(clock: clock, calendar: TestCalendar.berlin())
        let rewards = RewardsStore(
            repository: repository, dateContext: dateContext, clock: clock)
        let workshop = WorkshopStore(repository: repository, clock: clock)
        return (workshop, rewards, repository, store, clock)
    }

    func testPlaceOnlyUnlockedBadgeAndPersists() {
        var progress = AppProgress()
        progress.rewards.unlockedBadges = [.ersteBuerste]
        let (workshop, rewards, repository, store, _) = makeStore(progress: progress)
        XCTAssertEqual(rewards.unlockedBadgeList, [.ersteBuerste])

        let placement = workshop.place(.ersteBuerste, atX: 0.4, y: 0.6)
        XCTAssertNotNil(placement)
        XCTAssertEqual(workshop.placements.count, 1)
        XCTAssertEqual(repository.workshop.placements.count, 1)
        XCTAssertEqual(store.saveCount, 1)

        XCTAssertNil(workshop.place(.siebenTage, atX: 0.2, y: 0.2))
        XCTAssertEqual(store.saveCount, 1)
    }

    func testMoveRemoveAndClearPersist() {
        var progress = AppProgress()
        progress.rewards.unlockedBadges = [.ersteBuerste]
        let (workshop, _, repository, store, _) = makeStore(progress: progress)
        guard let placement = workshop.place(.ersteBuerste, atX: 0.4, y: 0.4) else {
            return XCTFail("Expected a placement")
        }

        workshop.move(id: placement.id, toX: 0.6, y: 0.7)
        XCTAssertEqual(repository.workshop.placements.first?.x ?? 0, 0.6, accuracy: 0.0001)
        XCTAssertEqual(repository.workshop.placements.first?.y ?? 0, 0.7, accuracy: 0.0001)
        XCTAssertEqual(store.saveCount, 2)

        workshop.remove(id: placement.id)
        XCTAssertTrue(workshop.placements.isEmpty)
        XCTAssertEqual(store.saveCount, 3)

        XCTAssertNotNil(workshop.place(.ersteBuerste, atX: 0.5, y: 0.5))
        workshop.clear()
        XCTAssertTrue(workshop.placements.isEmpty)
        XCTAssertTrue(store.stored.workshop.placements.isEmpty)
        XCTAssertEqual(store.saveCount, 5)
    }

    // MARK: - Arena puzzle (#45)

    func testStartPuzzleCreatesShuffledPuzzleAndPersists() {
        let (workshop, _, repository, store, _) = makeStore()

        XCTAssertNil(workshop.puzzle)
        workshop.startPuzzle(gridSize: 6)

        XCTAssertEqual(workshop.puzzle?.gridSize, 6)
        XCTAssertEqual(workshop.puzzle?.image, .arena)
        XCTAssertEqual(workshop.puzzle?.pieceCount, 36)
        XCTAssertEqual(workshop.puzzle?.tray.count, 36)
        XCTAssertEqual(repository.workshop.puzzle?.gridSize, 6)
        XCTAssertEqual(store.stored.workshop.puzzle?.gridSize, 6)
        XCTAssertEqual(store.saveCount, 1)
    }

    func testPlacePuzzlePieceHandlesAcceptedAndRejectedMoves() {
        let (workshop, _, _, store, _) = makeStore()

        // No puzzle started yet.
        XCTAssertFalse(workshop.placePuzzlePiece(0, atSlot: 0))
        XCTAssertEqual(store.saveCount, 0)

        workshop.startPuzzle(gridSize: 4)
        let saves = store.saveCount
        // Wrong slot: rejected without saving.
        XCTAssertFalse(workshop.placePuzzlePiece(0, atSlot: 1))
        XCTAssertEqual(store.saveCount, saves)

        // Correct slot: accepted and saved.
        XCTAssertTrue(workshop.placePuzzlePiece(0, atSlot: 0))
        XCTAssertEqual(store.saveCount, saves + 1)
        XCTAssertEqual(workshop.puzzle?.board[0], 0)

        // Already placed / occupied slot: rejected without saving.
        XCTAssertFalse(workshop.placePuzzlePiece(0, atSlot: 0))
        XCTAssertEqual(store.saveCount, saves + 1)
    }

    func testCompletingPuzzleRecordsCompletionAndResetClearsOnlyPuzzle() {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 12, 20, 0))
        var progress = AppProgress()
        progress.rewards.unlockedBadges = [.ersteBuerste]
        let (workshop, _, repository, store, _) = makeStore(progress: progress, clock: clock)
        _ = workshop.place(.ersteBuerste, atX: 0.5, y: 0.5)
        let savesAfterSticker = store.saveCount

        workshop.startPuzzle(gridSize: 4)
        for piece in 0..<workshop.puzzle!.pieceCount {
            XCTAssertTrue(workshop.placePuzzlePiece(piece, atSlot: piece))
        }

        XCTAssertTrue(workshop.puzzle?.isComplete ?? false)
        XCTAssertEqual(workshop.puzzle?.completedAt, clock.now)
        XCTAssertEqual(store.stored.workshop.puzzle?.completedAt, clock.now)
        XCTAssertEqual(workshop.placements.count, 1)
        XCTAssertEqual(store.saveCount, savesAfterSticker + 1 + 16)

        workshop.resetPuzzle()
        XCTAssertNil(workshop.puzzle)
        XCTAssertNil(repository.workshop.puzzle)
        XCTAssertEqual(workshop.placements.count, 1, "Reset puzzle keeps the free mosaic")
        XCTAssertEqual(store.saveCount, savesAfterSticker + 1 + 16 + 1)

        // Resetting again is a no-op.
        workshop.resetPuzzle()
        XCTAssertEqual(store.saveCount, savesAfterSticker + 1 + 16 + 1)
    }

    func testRestartingAnInProgressPuzzleReplacesItWithTheNewGridSize() {
        let (workshop, _, repository, store, _) = makeStore()
        workshop.startPuzzle(gridSize: 8)
        XCTAssertTrue(workshop.placePuzzlePiece(0, atSlot: 0))
        XCTAssertEqual(workshop.puzzle?.placedCount, 1)
        let saves = store.saveCount

        workshop.startPuzzle(gridSize: 4)

        XCTAssertEqual(workshop.puzzle?.gridSize, 4)
        XCTAssertEqual(workshop.puzzle?.placedCount, 0)
        XCTAssertEqual(workshop.puzzle?.tray.count, 16)
        XCTAssertNil(workshop.puzzle?.completedAt)
        XCTAssertEqual(repository.workshop.puzzle?.gridSize, 4)
        XCTAssertEqual(store.stored.workshop.puzzle?.placedCount, 0)
        XCTAssertEqual(store.saveCount, saves + 1)
    }

    func testLegacyProgressLoadsWithoutPuzzle() {
        var progress = AppProgress()
        progress.workshop = WorkshopState(placements: [])
        let (workshop, _, _, _, _) = makeStore(progress: progress)
        XCTAssertNil(workshop.puzzle)
    }

    func testStartPuzzleWithLegionaryHelmetPersistsItsImage() {
        let (workshop, _, repository, store, _) = makeStore()
        workshop.startPuzzle(gridSize: 4, image: .legionaryHelmet)

        XCTAssertEqual(workshop.puzzle?.image, .legionaryHelmet)
        XCTAssertEqual(repository.workshop.puzzle?.image, .legionaryHelmet)
        XCTAssertEqual(store.stored.workshop.puzzle?.image, .legionaryHelmet)
        XCTAssertEqual(store.saveCount, 1)

        // A completed helmet puzzle keeps its image when a new one starts.
        for piece in 0..<(workshop.puzzle?.pieceCount ?? 0) {
            XCTAssertTrue(workshop.placePuzzlePiece(piece, atSlot: piece))
        }
        XCTAssertTrue(workshop.puzzle?.isComplete ?? false)
        workshop.startPuzzle(gridSize: 4, image: workshop.puzzle?.image ?? .arena)
        XCTAssertEqual(workshop.puzzle?.image, .legionaryHelmet)
        XCTAssertFalse(workshop.puzzle?.isComplete ?? true)
    }
}
