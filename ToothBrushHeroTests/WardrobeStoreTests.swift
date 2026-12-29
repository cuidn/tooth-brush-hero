import BrushCore
import XCTest

@testable import ToothBrushHero

@MainActor
final class WardrobeStoreTests: XCTestCase {

    private func makeStore(
        progress: AppProgress = AppProgress()
    ) -> (WardrobeStore, RewardsStore, FakeStore) {
        let store = FakeStore()
        store.stored = progress
        let repository = ProgressRepository(
            store: store, clock: FakeClock(), options: LaunchOptions())
        let dateContext = AppDateContext(clock: FakeClock(), calendar: TestCalendar.berlin())
        let rewards = RewardsStore(
            repository: repository, dateContext: dateContext, clock: FakeClock())
        let wardrobe = WardrobeStore(repository: repository)
        return (wardrobe, rewards, store)
    }

    func testLockedSelectionIsRejectedWithoutSaving() {
        let (wardrobe, _, store) = makeStore()

        XCTAssertFalse(wardrobe.selectHeadgear(.laurel))
        XCTAssertFalse(wardrobe.selectBackgear(.purpleCloak))
        XCTAssertFalse(wardrobe.selectExtragear(.eagleStandard))
        XCTAssertEqual(store.saveCount, 0)
    }

    func testUnlockedSelectionPersistsAndRepeatedSelectionIsNoOp() {
        var progress = AppProgress()
        progress.rewards.completedSessions = 30
        progress.rewards.bestStreak = 14
        let (wardrobe, _, store) = makeStore(progress: progress)

        XCTAssertTrue(wardrobe.selectHeadgear(.laurel))
        XCTAssertEqual(store.stored.outfit.head, .laurel)
        XCTAssertTrue(wardrobe.selectBackgear(.purpleCloak))
        XCTAssertTrue(wardrobe.selectExtragear(.eagleStandard))
        XCTAssertEqual(wardrobe.outfit.head, .laurel)
        XCTAssertEqual(wardrobe.outfit.back, .purpleCloak)
        XCTAssertEqual(wardrobe.outfit.extra, .eagleStandard)
        XCTAssertEqual(store.saveCount, 3)

        XCTAssertTrue(wardrobe.selectHeadgear(.laurel))
        XCTAssertEqual(store.saveCount, 3)
    }

    func testOutfitIsSanitisedAgainstCurrentRewards() {
        var progress = AppProgress()
        progress.outfit.head = .laurel
        progress.outfit.back = .purpleCloak
        let (wardrobe, _, _) = makeStore(progress: progress)

        XCTAssertEqual(wardrobe.outfit.head, .helmet)
        XCTAssertEqual(wardrobe.outfit.back, .none)
    }

    func testSelectionStaysWhenRewardsUnlockTheItem() {
        var progress = AppProgress()
        progress.outfit.head = .laurel
        progress.rewards.bestStreak = 3
        let (wardrobe, _, _) = makeStore(progress: progress)

        XCTAssertEqual(wardrobe.outfit.head, .laurel)
    }
}
