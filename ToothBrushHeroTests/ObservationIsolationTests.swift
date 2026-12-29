import BrushCore
import Observation
import XCTest

@testable import ToothBrushHero

/// Proves that Observation tracks the store properties a view actually reads,
/// not a single coarse progress object (#8). `onChange` runs synchronously on
/// the mutating (main) actor, so the counters are safe.
private final class ChangeCounter: @unchecked Sendable {
    var count = 0
}

@MainActor
final class ObservationIsolationTests: XCTestCase {

    private func makeModel(
        progress: AppProgress = AppProgress(),
        clock: FakeClock = FakeClock()
    ) -> (AppModel, FakeClock) {
        let store = FakeStore()
        store.stored = progress
        let model = AppModel(
            store: store,
            calendar: TestCalendar.berlin(),
            clock: clock,
            speech: FakeSpeech(),
            audio: FakeAudio(),
            haptics: FakeHaptics()
        )
        return (model, clock)
    }

    func testWorkshopReadIsNotInvalidatedBySettingsOrRewards() {
        let (model, clock) = makeModel()
        let counter = ChangeCounter()

        withObservationTracking {
            _ = model.workshop.placements
        } onChange: {
            counter.count += 1
        }

        model.settings.setVoiceEnabled(false)
        _ = model.rewards.completeSession(at: clock.now)
        XCTAssertEqual(counter.count, 0)
    }

    func testRewardReadIsNotInvalidatedByWorkshopOrSettings() {
        var progress = AppProgress()
        progress.rewards.unlockedBadges = [.ersteBuerste]
        progress.workshop = WorkshopState(placements: [
            MosaicPlacement(badge: .ersteBuerste, x: 0.5, y: 0.5)
        ])
        let (model, clock) = makeModel(progress: progress)
        guard let placement = model.workshop.placements.first else {
            return XCTFail("Expected a seeded placement")
        }
        let counter = ChangeCounter()

        withObservationTracking {
            _ = model.rewards.coins
        } onChange: {
            counter.count += 1
        }

        model.workshop.move(id: placement.id, toX: 0.4, y: 0.4)
        model.settings.setVoiceEnabled(false)
        XCTAssertEqual(counter.count, 0)

        _ = model.rewards.completeSession(at: clock.now)
        XCTAssertEqual(counter.count, 1)
    }

    func testSettingsReadIsNotInvalidatedByOtherSettings() {
        let (model, _) = makeModel()
        let counter = ChangeCounter()

        withObservationTracking {
            _ = model.settings.mode
        } onChange: {
            counter.count += 1
        }

        model.settings.setVoiceEnabled(false)
        XCTAssertEqual(counter.count, 0)

        model.settings.setMode(.twoMinutes)
        XCTAssertEqual(counter.count, 1)
    }
}
