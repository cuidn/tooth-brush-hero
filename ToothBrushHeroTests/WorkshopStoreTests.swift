import BrushCore
import XCTest

@testable import ToothBrushHero

@MainActor
final class WorkshopStoreTests: XCTestCase {

    private func makeStore(
        progress: AppProgress = AppProgress()
    ) -> (WorkshopStore, RewardsStore, ProgressRepository, FakeStore) {
        let store = FakeStore()
        store.stored = progress
        let repository = ProgressRepository(
            store: store, clock: FakeClock(), options: LaunchOptions())
        let dateContext = AppDateContext(clock: FakeClock(), calendar: TestCalendar.berlin())
        let rewards = RewardsStore(
            repository: repository, dateContext: dateContext, clock: FakeClock())
        let workshop = WorkshopStore(repository: repository, rewards: rewards)
        return (workshop, rewards, repository, store)
    }

    func testPlaceOnlyUnlockedBadgeAndPersists() {
        var progress = AppProgress()
        progress.rewards.unlockedBadges = [.ersteBuerste]
        let (workshop, _, repository, store) = makeStore(progress: progress)
        XCTAssertEqual(workshop.unlockedBadgeList, [.ersteBuerste])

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
        let (workshop, _, repository, store) = makeStore(progress: progress)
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
}
