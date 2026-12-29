import XCTest

@testable import BrushCore

/// Regression tests for the persistence hardening introduced in v1.6 (#13).
final class PersistenceHardeningTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var store: UserDefaultsProgressStore!
    private var stamp: TimeInterval = 1_700_000_000

    override func setUp() {
        super.setUp()
        suiteName = "PersistenceHardeningTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        store = UserDefaultsProgressStore(
            defaults: defaults,
            now: { [unowned self] in
                Date(timeIntervalSince1970: self.stamp)
            })
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        store = nil
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    private func decode<Value: Decodable>(_ type: Value.Type, from json: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(json.utf8))
    }

    // H1
    func testSchemaVersionIsWrittenAndDefaultsToOneForOldSaves() throws {
        let fresh = AppProgress()
        XCTAssertEqual(fresh.schemaVersion, AppProgress.currentSchemaVersion)
        XCTAssertEqual(AppProgress.currentSchemaVersion, 2)

        let encoded = try JSONEncoder().encode(fresh)
        let object = try XCTUnwrap(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        XCTAssertEqual(object["schemaVersion"] as? Int, 2)

        // Missing schemaVersion = a save from v1.0 - v1.5.
        var legacyObject = object
        legacyObject.removeValue(forKey: "schemaVersion")
        let legacyData = try JSONSerialization.data(withJSONObject: legacyObject)
        let decoded = try JSONDecoder().decode(AppProgress.self, from: legacyData)
        XCTAssertEqual(decoded.schemaVersion, 1)
        XCTAssertEqual(decoded.rewards, fresh.rewards)
        XCTAssertEqual(decoded.settings, fresh.settings)
        XCTAssertEqual(decoded.workshop, fresh.workshop)
        XCTAssertEqual(decoded.outfit, fresh.outfit)
    }

    // H2
    func testCompleteV10FixtureDecodesWithDefaults() throws {
        // Shape of a first-release save: only rewards + settings, no
        // schemaVersion / workshop / outfit / musicEnabled. Non-string
        // dictionary keys (DayKey) are encoded as alternating key/value
        // entries in an array by JSONEncoder.
        let legacy = """
            {
              "rewards": {
                "coins": 4,
                "completedSessions": 3,
                "currentStreak": 2,
                "bestStreak": 2,
                "lastCompletedDay": {"year": 2025, "month": 5, "day": 11},
                "completedDays": [
                  {"year": 2025, "month": 5, "day": 10},
                  {"year": 2025, "month": 5, "day": 11}
                ],
                "sessionsByDay": [
                  {"year": 2025, "month": 5, "day": 11}, 2
                ],
                "unlockedBadges": ["ersteBuerste", "doppelPutzer"]
              },
              "settings": {
                "mode": "twoMinutes",
                "voiceEnabled": false,
                "soundEnabled": true
              }
            }
            """
        let decoded = try decode(AppProgress.self, from: legacy)
        XCTAssertEqual(decoded.schemaVersion, 1)
        XCTAssertEqual(decoded.rewards.coins, 4)
        XCTAssertEqual(decoded.rewards.completedSessions, 3)
        XCTAssertEqual(decoded.rewards.sessionsByDay[TestSupport.day(2025, 5, 11)], 2)
        XCTAssertEqual(decoded.rewards.unlockedBadges, [.ersteBuerste, .doppelPutzer])
        XCTAssertEqual(decoded.settings.mode, .twoMinutes)
        XCTAssertFalse(decoded.settings.voiceEnabled)
        XCTAssertTrue(decoded.settings.soundEnabled)
        XCTAssertTrue(decoded.settings.musicEnabled, "Missing musicEnabled defaults to on")
        XCTAssertEqual(decoded.workshop, WorkshopState())
        XCTAssertEqual(decoded.outfit, MiloOutfit())
    }

    // H3
    func testUnknownFutureFieldsAreIgnored() throws {
        var progress = AppProgress()
        progress.rewards.coins = 3
        let encoded = try JSONEncoder().encode(progress)
        var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object["futureFeature"] = ["enabled": true]
        if var rewards = object["rewards"] as? [String: Any] {
            rewards["futureCounter"] = 99
            object["rewards"] = rewards
        }
        let data = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(AppProgress.self, from: data)
        XCTAssertEqual(decoded.rewards.coins, 3)
        XCTAssertEqual(decoded.rewards.completedSessions, 0)
        XCTAssertEqual(decoded.settings, progress.settings)
    }

    // H4
    func testTolerantNestedModelsFallBackToDefaults() throws {
        // Missing fields in RewardState.
        let partialRewards = try decode(RewardState.self, from: #"{"coins": 9}"#)
        XCTAssertEqual(partialRewards.coins, 9)
        XCTAssertEqual(partialRewards.completedSessions, 0)
        XCTAssertEqual(partialRewards.currentStreak, 0)
        XCTAssertNil(partialRewards.lastCompletedDay)
        XCTAssertTrue(partialRewards.completedDays.isEmpty)

        // Missing / unknown outfit slots.
        let partialOutfit = try decode(
            MiloOutfit.self,
            from: #"{"head": "laurel", "back": "doesNotExist"}"#
        )
        XCTAssertEqual(partialOutfit.head, .laurel)
        XCTAssertEqual(partialOutfit.back, .none)
        XCTAssertEqual(partialOutfit.extra, .none)

        // Unknown mode / wrong-typed booleans fall back, not crash.
        let partialSettings = try decode(
            AppSettings.self,
            from: #"{"mode": "hourly", "voiceEnabled": "yes"}"#
        )
        XCTAssertEqual(partialSettings.mode, .threeMinutes)
        XCTAssertTrue(partialSettings.voiceEnabled)
        XCTAssertTrue(partialSettings.soundEnabled)
        XCTAssertTrue(partialSettings.musicEnabled)

        // A wrong top-level type for rewards is a real corruption: it throws
        // so the store can back the payload up instead of dropping it.
        XCTAssertThrowsError(
            try decode(AppProgress.self, from: #"{"rewards": "not an object"}"#)
        )
    }

    // H5
    func testWorkshopDecodingIsLossyClampedAndCapped() throws {
        let valid = """
            {"placements": [
              {"id": "11111111-1111-1111-1111-111111111111", "badge": "ersteBuerste", "x": 0.4, "y": 0.6},
              {"badge": "doublesNothing"},
              {"id": "22222222-2222-2222-2222-222222222222", "badge": "doppelPutzer", "x": 9, "y": -9},
              {"id": "33333333-3333-3333-3333-333333333333"},
              {"id": "44444444-4444-4444-4444-444444444444", "badge": "dreiTage"}
            ]}
            """
        let decoded = try decode(WorkshopState.self, from: valid)
        // Invalid badge entries (2 and 4) are dropped; the rest are kept.
        XCTAssertEqual(decoded.placements.count, 3)
        XCTAssertEqual(decoded.placements[0].badge, .ersteBuerste)
        XCTAssertEqual(decoded.placements[0].x, 0.4, accuracy: 0.0001)
        XCTAssertEqual(decoded.placements[1].badge, .doppelPutzer)
        XCTAssertEqual(decoded.placements[1].x, 1 - WorkshopState.positionMargin, accuracy: 0.0001)
        XCTAssertEqual(decoded.placements[1].y, WorkshopState.positionMargin, accuracy: 0.0001)
        // Missing id / coordinates get safe defaults.
        XCTAssertNotEqual(decoded.placements[2].id, decoded.placements[0].id)
        XCTAssertEqual(decoded.placements[2].x, 0.5, accuracy: 0.0001)
        XCTAssertEqual(decoded.placements[2].y, 0.5, accuracy: 0.0001)

        // Duplicate ids are dropped and the list is capped at maxPlacements.
        let cap = WorkshopState.maxPlacements
        let many = (0..<(cap + 15)).map { index in
            MosaicPlacement(badge: .ersteBuerste, x: 0.2 + Double(index % 5) * 0.1, y: 0.5)
        }
        let capped = WorkshopState(placements: many)
        XCTAssertEqual(capped.placements.count, cap)
        let duplicate = MosaicPlacement(
            id: capped.placements[0].id,
            badge: .ersteBuerste,
            x: 0.5,
            y: 0.5
        )
        XCTAssertEqual(WorkshopState(placements: [capped.placements[0], duplicate]).placements.count, 1)
    }

    // H6
    func testWorkshopPlaceEnforcesMaximum() {
        var state = WorkshopState()
        for _ in 0..<WorkshopState.maxPlacements {
            XCTAssertNotNil(state.place(badge: .ersteBuerste, x: 0.5, y: 0.5, unlockedBadges: [.ersteBuerste]))
        }
        XCTAssertNil(state.place(badge: .ersteBuerste, x: 0.5, y: 0.5, unlockedBadges: [.ersteBuerste]))
        XCTAssertEqual(state.placements.count, WorkshopState.maxPlacements)
    }

    // H7
    func testCorruptBackupKeepsOnlyLatestAndSaveOverwritesMainKey() throws {
        let firstRaw = Data("first corrupt".utf8)
        defaults.set(firstRaw, forKey: UserDefaultsProgressStore.defaultKey)
        stamp = 100
        var firstBackupKey: String?
        XCTAssertThrowsError(try store.load()) { error in
            if case ProgressStoreError.corruptPayload(let key) = error { firstBackupKey = key }
        }
        let firstKey = try XCTUnwrap(firstBackupKey)
        XCTAssertTrue(firstKey.hasSuffix(".corrupt.100"))
        XCTAssertEqual(defaults.data(forKey: firstKey), firstRaw)

        let secondRaw = Data("second corrupt".utf8)
        defaults.set(secondRaw, forKey: UserDefaultsProgressStore.defaultKey)
        stamp = 200
        var secondBackupKey: String?
        XCTAssertThrowsError(try store.load()) { error in
            if case ProgressStoreError.corruptPayload(let key) = error { secondBackupKey = key }
        }
        let secondKey = try XCTUnwrap(secondBackupKey)
        XCTAssertTrue(secondKey.hasSuffix(".corrupt.200"))
        XCTAssertEqual(defaults.data(forKey: secondKey), secondRaw)
        XCTAssertNil(defaults.data(forKey: firstKey), "Only the latest corrupt backup is kept")

        // A successful save replaces the main key, the backup stays intact.
        var fresh = AppProgress()
        fresh.rewards.coins = 5
        try store.save(fresh)
        XCTAssertEqual(try store.load().rewards.coins, 5)
        XCTAssertEqual(defaults.data(forKey: secondKey), secondRaw)
    }

    // H8
    func testLegacyWorkshopAndOutfitSavesRoundTripThroughStore() throws {
        // A v1.4-style payload: no musicEnabled, no schemaVersion, no freeze.
        // Encode the current model, then strip the newer keys to simulate it.
        var progress = AppProgress()
        progress.rewards.coins = 2
        progress.rewards.completedSessions = 2
        progress.workshop.place(badge: .ersteBuerste, x: 0.3, y: 0.6, unlockedBadges: [.ersteBuerste])
        progress.outfit = MiloOutfit(head: .laurel, back: .sagum, extra: .none)

        let encoded = try JSONEncoder().encode(progress)
        var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "schemaVersion")
        if var settings = object["settings"] as? [String: Any] {
            settings.removeValue(forKey: "musicEnabled")
            object["settings"] = settings
        }
        let legacyData = try JSONSerialization.data(withJSONObject: object)
        defaults.set(legacyData, forKey: UserDefaultsProgressStore.defaultKey)

        let loaded = try store.load()
        XCTAssertEqual(loaded.schemaVersion, 1)
        XCTAssertEqual(loaded.rewards.coins, 2)
        XCTAssertTrue(loaded.settings.musicEnabled)
        XCTAssertEqual(loaded.workshop.placements.count, 1)
        XCTAssertEqual(loaded.workshop.placements.first?.badge, .ersteBuerste)
        XCTAssertEqual(loaded.outfit, progress.outfit)
    }
}
