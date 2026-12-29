import XCTest

@testable import BrushCore

final class WorkshopTests: XCTestCase {

    // W1
    func testEmptyWorkshopHasNoPlacements() {
        let state = WorkshopState()
        XCTAssertTrue(state.placements.isEmpty)
        XCTAssertEqual(state, WorkshopState(placements: []))
    }

    // W2
    func testPlaceUnlockedBadgeAddsPlacementAndClampsCoordinates() throws {
        var state = WorkshopState()
        let unlocked: Set<BadgeID> = [.ersteBuerste]
        let placement = try XCTUnwrap(
            state.place(badge: .ersteBuerste, x: -5, y: 2, unlockedBadges: unlocked)
        )
        XCTAssertEqual(state.placements.count, 1)
        XCTAssertEqual(placement.badge, .ersteBuerste)
        XCTAssertEqual(placement.x, WorkshopState.positionMargin, accuracy: 0.0001)
        XCTAssertEqual(placement.y, 1 - WorkshopState.positionMargin, accuracy: 0.0001)
        XCTAssertEqual(state.placements.first?.id, placement.id)

        // Valid coordinates are kept as given.
        let centred = try XCTUnwrap(
            state.place(badge: .ersteBuerste, x: 0.4, y: 0.6, unlockedBadges: unlocked)
        )
        XCTAssertEqual(centred.x, 0.4, accuracy: 0.0001)
        XCTAssertEqual(centred.y, 0.6, accuracy: 0.0001)
        XCTAssertNotEqual(centred.id, placement.id)
        XCTAssertEqual(state.placements.count, 2)
    }

    // W3
    func testPlacingLockedBadgeIsRejected() {
        var state = WorkshopState()
        let result = state.place(badge: .siebenTage, x: 0.5, y: 0.5, unlockedBadges: [.ersteBuerste])
        XCTAssertNil(result)
        XCTAssertTrue(state.placements.isEmpty)
    }

    // W4
    func testMoveUpdatesPositionAndClamps() {
        var state = WorkshopState()
        let placement = state.place(
            badge: .ersteBuerste,
            x: 0.5,
            y: 0.5,
            unlockedBadges: [.ersteBuerste]
        )!

        state.move(id: placement.id, x: 0.2, y: 0.8)
        XCTAssertEqual(state.placements[0].x, 0.2, accuracy: 0.0001)
        XCTAssertEqual(state.placements[0].y, 0.8, accuracy: 0.0001)

        state.move(id: placement.id, x: 9, y: -9)
        XCTAssertEqual(state.placements[0].x, 1 - WorkshopState.positionMargin, accuracy: 0.0001)
        XCTAssertEqual(state.placements[0].y, WorkshopState.positionMargin, accuracy: 0.0001)

        // Non-finite coordinates fall back to the centre.
        state.move(id: placement.id, x: .nan, y: .infinity)
        XCTAssertEqual(state.placements[0].x, 0.5)
        XCTAssertEqual(state.placements[0].y, 0.5)

        // Unknown ids are ignored.
        state.move(id: UUID(), x: 0.1, y: 0.1)
        XCTAssertEqual(state.placements[0].x, 0.5)
        XCTAssertEqual(state.placements[0].y, 0.5)
    }

    // W5
    func testRemoveAndRemoveAll() {
        var state = WorkshopState()
        let first = state.place(badge: .ersteBuerste, x: 0.3, y: 0.3, unlockedBadges: [.ersteBuerste])!
        let second = state.place(badge: .ersteBuerste, x: 0.6, y: 0.6, unlockedBadges: [.ersteBuerste])!

        state.remove(id: UUID())
        XCTAssertEqual(state.placements.count, 2)

        state.remove(id: first.id)
        XCTAssertEqual(state.placements.map(\.id), [second.id])

        state.removeAll()
        XCTAssertTrue(state.placements.isEmpty)
    }

    // W6
    func testWorkshopStateCodableRoundTrip() throws {
        var state = WorkshopState()
        let placement = state.place(badge: .ersteBuerste, x: 0.25, y: 0.75, unlockedBadges: [.ersteBuerste])!
        state.place(badge: .doppelPutzer, x: 0.7, y: 0.4, unlockedBadges: [.doppelPutzer])

        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(WorkshopState.self, from: data)
        XCTAssertEqual(decoded, state)
        XCTAssertEqual(decoded.placements.first?.id, placement.id)
        XCTAssertEqual(decoded.placements.map(\.badge), [.ersteBuerste, .doppelPutzer])
    }

    // W7
    func testLegacyProgressWithoutWorkshopStillDecodes() throws {
        var rewards = RewardState(
            coins: 4,
            completedSessions: 3,
            currentStreak: 2,
            bestStreak: 2,
            lastCompletedDay: TestSupport.day(2025, 5, 11),
            completedDays: [TestSupport.day(2025, 5, 10), TestSupport.day(2025, 5, 11)],
            sessionsByDay: [TestSupport.day(2025, 5, 11): 2],
            unlockedBadges: [.ersteBuerste, .doppelPutzer]
        )
        rewards.coins = 4
        let settings = AppSettings(mode: .twoMinutes, voiceEnabled: false, soundEnabled: true)
        let progress = AppProgress(rewards: rewards, settings: settings)

        // Simulate a save written by v1.0 - v1.2: encoded without the new key.
        let encoded = try JSONEncoder().encode(progress)
        var object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        XCTAssertNotNil(object["workshop"], "New saves should contain the workshop key")
        object.removeValue(forKey: "workshop")
        let legacyData = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(AppProgress.self, from: legacyData)
        XCTAssertEqual(decoded.rewards, progress.rewards)
        XCTAssertEqual(decoded.settings, progress.settings)
        XCTAssertEqual(decoded.workshop, WorkshopState())
        XCTAssertTrue(decoded.workshop.placements.isEmpty)
    }

    // W8
    func testWorkshopStateRoundTripsThroughTheStore() throws {
        let suiteName = "WorkshopTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsProgressStore(defaults: defaults)

        var progress = AppProgress()
        progress.rewards.unlockedBadges = [.ersteBuerste]
        progress.workshop.place(
            badge: .ersteBuerste,
            x: 0.3,
            y: 0.7,
            unlockedBadges: progress.rewards.unlockedBadges
        )
        try store.save(progress)
        XCTAssertEqual(try store.load(), progress)
        XCTAssertEqual(try store.load().workshop.placements.count, 1)

        store.reset()
        let reset = try store.load()
        XCTAssertEqual(reset.workshop, WorkshopState())
        XCTAssertEqual(reset, AppProgress())
    }

    // W9
    func testAppProgressDefaultIncludesEmptyWorkshop() {
        let progress = AppProgress()
        XCTAssertEqual(progress.workshop, WorkshopState())
        XCTAssertTrue(progress.workshop.placements.isEmpty)
    }
}
