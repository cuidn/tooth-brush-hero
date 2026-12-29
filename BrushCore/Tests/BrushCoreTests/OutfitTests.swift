import XCTest

@testable import BrushCore

final class OutfitTests: XCTestCase {

    private func rewards(
        completedSessions: Int = 0,
        bestStreak: Int = 0
    ) -> RewardState {
        RewardState(
            coins: completedSessions,
            completedSessions: completedSessions,
            currentStreak: bestStreak,
            bestStreak: bestStreak
        )
    }

    func testRequirementsUseTheirOwnProgressAndThreshold() {
        let sessionRequirement = UnlockRequirement.sessions(5)
        let streakRequirement = UnlockRequirement.streak(3)
        let state = rewards(completedSessions: 4, bestStreak: 2)
        XCTAssertEqual(sessionRequirement.progress(for: state).current, 4)
        XCTAssertEqual(sessionRequirement.progress(for: state).target, 5)
        XCTAssertFalse(sessionRequirement.isMet(by: state))
        XCTAssertTrue(sessionRequirement.isMet(by: rewards(completedSessions: 5)))
        XCTAssertFalse(streakRequirement.isMet(by: state))
        XCTAssertTrue(streakRequirement.isMet(by: rewards(bestStreak: 3)))
    }

    func testTwoSessionsMustOccurOnTheSameDay() {
        let first = DayKey(year: 2026, month: 1, day: 1)
        let second = first.adding(days: 1)
        var state = RewardState(sessionsByDay: [first: 1, second: 1])
        let requirement = UnlockRequirement.twoSessionsInOneDay
        XCTAssertEqual(requirement.progress(for: state).current, 1)
        XCTAssertFalse(requirement.isMet(by: state))
        state.sessionsByDay[second] = 2
        XCTAssertTrue(requirement.isMet(by: state))
    }

    func testGearCatalogCountsAvailableItems() {
        XCTAssertEqual(GearCatalog.requirements.count, 10)
        XCTAssertEqual(GearCatalog.unlockedCount(by: rewards()), 4)
        XCTAssertEqual(GearCatalog.unlockedCount(by: rewards(completedSessions: 30, bestStreak: 14)), 10)
    }

    // O1
    func testDefaultOutfitAndFreshUnlocks() {
        let fresh = rewards()
        let outfit = MiloOutfit()
        XCTAssertEqual(outfit.head, .helmet)
        XCTAssertEqual(outfit.back, .none)
        XCTAssertEqual(outfit.extra, .none)
        XCTAssertEqual(outfit.sanitized(for: fresh), outfit)

        // Head: no headgear and the classic helmet are always available.
        XCTAssertTrue(Headgear.none.isUnlocked(by: fresh))
        XCTAssertTrue(Headgear.helmet.isUnlocked(by: fresh))
        XCTAssertFalse(Headgear.laurel.isUnlocked(by: fresh))
        XCTAssertFalse(Headgear.centurionHelmet.isUnlocked(by: fresh))

        // Back: only "none" at the beginning.
        XCTAssertTrue(Backgear.none.isUnlocked(by: fresh))
        XCTAssertFalse(Backgear.sagum.isUnlocked(by: fresh))
        XCTAssertFalse(Backgear.purpleCloak.isUnlocked(by: fresh))

        // Extra: only "none" at the beginning.
        XCTAssertTrue(ExtraGear.none.isUnlocked(by: fresh))
        XCTAssertFalse(ExtraGear.shield.isUnlocked(by: fresh))
        XCTAssertFalse(ExtraGear.eagleStandard.isUnlocked(by: fresh))
    }

    // O2
    func testUnlockThresholds() {
        // Streak-based items.
        XCTAssertFalse(Headgear.laurel.isUnlocked(by: rewards(bestStreak: 2)))
        XCTAssertTrue(Headgear.laurel.isUnlocked(by: rewards(bestStreak: 3)))
        XCTAssertFalse(Headgear.centurionHelmet.isUnlocked(by: rewards(bestStreak: 6)))
        XCTAssertTrue(Headgear.centurionHelmet.isUnlocked(by: rewards(bestStreak: 7)))
        XCTAssertFalse(Backgear.purpleCloak.isUnlocked(by: rewards(bestStreak: 13)))
        XCTAssertTrue(Backgear.purpleCloak.isUnlocked(by: rewards(bestStreak: 14)))

        // Session-count items.
        XCTAssertFalse(Backgear.sagum.isUnlocked(by: rewards(completedSessions: 4)))
        XCTAssertTrue(Backgear.sagum.isUnlocked(by: rewards(completedSessions: 5)))
        XCTAssertFalse(ExtraGear.shield.isUnlocked(by: rewards(completedSessions: 9)))
        XCTAssertTrue(ExtraGear.shield.isUnlocked(by: rewards(completedSessions: 10)))
        XCTAssertFalse(ExtraGear.eagleStandard.isUnlocked(by: rewards(completedSessions: 29)))
        XCTAssertTrue(ExtraGear.eagleStandard.isUnlocked(by: rewards(completedSessions: 30)))

        // The other metric does not accidentally unlock an item.
        XCTAssertFalse(Backgear.sagum.isUnlocked(by: rewards(bestStreak: 99)))
        XCTAssertFalse(Headgear.laurel.isUnlocked(by: rewards(completedSessions: 99)))
    }

    // O3
    func testSanitizedFallsBackForLockedSelections() {
        let lockedOutfit = MiloOutfit(head: .centurionHelmet, back: .purpleCloak, extra: .eagleStandard)
        let fresh = rewards()
        XCTAssertEqual(lockedOutfit.sanitized(for: fresh), MiloOutfit())

        // Partially unlocked state: only the items the child earned survive.
        let partial = rewards(completedSessions: 10, bestStreak: 3)
        let outfit = MiloOutfit(head: .laurel, back: .sagum, extra: .shield)
        XCTAssertEqual(outfit.sanitized(for: partial), outfit)

        let tooMuch = MiloOutfit(head: .centurionHelmet, back: .purpleCloak, extra: .eagleStandard)
        let sanitized = tooMuch.sanitized(for: partial)
        XCTAssertEqual(sanitized.head, .helmet)  // centurion needs streak 7
        XCTAssertEqual(sanitized.back, .none)  // purple cloak needs streak 14
        XCTAssertEqual(sanitized.extra, .none)  // eagle standard needs 30 sessions
    }

    // O4
    func testOutfitCodableRoundTrip() throws {
        let outfit = MiloOutfit(head: .centurionHelmet, back: .purpleCloak, extra: .eagleStandard)
        let data = try JSONEncoder().encode(outfit)
        let decoded = try JSONDecoder().decode(MiloOutfit.self, from: data)
        XCTAssertEqual(decoded, outfit)
    }

    // O5
    func testLegacyProgressWithoutOutfitStillDecodes() throws {
        var progress = AppProgress()
        progress.rewards = rewards(completedSessions: 6, bestStreak: 4)
        progress.workshop.place(
            badge: .ersteBuerste,
            x: 0.3,
            y: 0.3,
            unlockedBadges: progress.rewards.unlockedBadges
        )
        progress.outfit = MiloOutfit(head: .laurel, back: .sagum, extra: .none)

        let encoded = try JSONEncoder().encode(progress)
        var object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: encoded) as? [String: Any]
        )
        XCTAssertNotNil(object["outfit"], "New saves should contain the outfit key")
        object.removeValue(forKey: "outfit")
        let legacyData = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(AppProgress.self, from: legacyData)
        XCTAssertEqual(decoded.rewards, progress.rewards)
        XCTAssertEqual(decoded.settings, progress.settings)
        XCTAssertEqual(decoded.workshop, progress.workshop)
        XCTAssertEqual(decoded.outfit, MiloOutfit())
    }

    // O6
    func testOutfitRoundTripsThroughTheStore() throws {
        let suiteName = "OutfitTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsProgressStore(defaults: defaults)

        var progress = AppProgress()
        progress.rewards = rewards(completedSessions: 30, bestStreak: 14)
        progress.outfit = MiloOutfit(head: .laurel, back: .purpleCloak, extra: .eagleStandard)
        try store.save(progress)
        XCTAssertEqual(try store.load(), progress)
        XCTAssertEqual(try store.load().outfit, progress.outfit)

        store.reset()
        let reset = try store.load()
        XCTAssertEqual(reset.outfit, MiloOutfit())
        XCTAssertEqual(reset, AppProgress())
    }

    // O7
    func testOutfitDefaultIsPartOfAppProgressDefault() {
        let progress = AppProgress()
        XCTAssertEqual(progress.outfit, MiloOutfit())
        XCTAssertEqual(progress.outfit.head, .helmet)
        XCTAssertEqual(progress.outfit.back, .none)
        XCTAssertEqual(progress.outfit.extra, .none)
    }
}
