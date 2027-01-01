import XCTest

@testable import BrushCore

final class AppSettingsTests: XCTestCase {

    // A1
    func testDefaultSettingsHaveMusicEnabled() {
        let settings = AppSettings()
        XCTAssertEqual(settings.mode, .threeMinutes)
        XCTAssertTrue(settings.voiceEnabled)
        XCTAssertTrue(settings.soundEnabled)
        XCTAssertTrue(settings.musicEnabled)
        XCTAssertEqual(AppProgress().settings, settings)
        XCTAssertEqual(AppProgress().settings.musicEnabled, true)
    }

    // A2
    func testSettingsRoundTripWithMusicDisabled() throws {
        let settings = AppSettings(
            mode: .twoMinutes,
            voiceEnabled: false,
            soundEnabled: false,
            musicEnabled: false
        )
        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded, settings)
        XCTAssertFalse(decoded.musicEnabled)
    }

    // A3
    func testSettingsWithoutMusicKeyDefaultToMusicOn() throws {
        var settings = AppSettings(mode: .twoMinutes, voiceEnabled: false, soundEnabled: true, musicEnabled: false)
        settings.soundEnabled = false
        let data = try JSONEncoder().encode(settings)
        var object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        XCTAssertNotNil(object["musicEnabled"], "New saves should contain the music key")
        object.removeValue(forKey: "musicEnabled")
        let legacyData = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(AppSettings.self, from: legacyData)
        XCTAssertEqual(decoded.mode, .twoMinutes)
        XCTAssertFalse(decoded.voiceEnabled)
        XCTAssertFalse(decoded.soundEnabled)
        XCTAssertTrue(decoded.musicEnabled, "Saves from v1.0 - v1.4 should default to music on")
    }

    // A4
    func testVeryOldSettingsPayloadFallsBackToDefaults() throws {
        // Minimal JSON that only contains one old key - like a very early save.
        let payload = try JSONSerialization.data(withJSONObject: ["mode": "twoMinutes"])
        let decoded = try JSONDecoder().decode(AppSettings.self, from: payload)
        XCTAssertEqual(decoded.mode, .twoMinutes)
        XCTAssertTrue(decoded.voiceEnabled)
        XCTAssertTrue(decoded.soundEnabled)
        XCTAssertTrue(decoded.musicEnabled)

        let empty = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(empty, AppSettings())
    }

    // A5
    func testLegacyProgressWithoutNewerKeysDecodesWithDefaults() throws {
        // Build a full progress, then strip everything introduced after v1.2:
        // workshop (v1.3), outfit (v1.4) and settings.musicEnabled (v1.5).
        var progress = AppProgress()
        progress.rewards.coins = 7
        progress.rewards.completedSessions = 7
        progress.rewards.bestStreak = 4
        progress.settings = AppSettings(
            mode: .twoMinutes, voiceEnabled: false, soundEnabled: false, musicEnabled: false)
        progress.workshop.place(
            badge: .ersteBuerste,
            x: 0.4,
            y: 0.4,
            unlockedBadges: [.ersteBuerste]
        )
        progress.outfit = MiloOutfit(head: .laurel, back: .sagum, extra: .none)

        let data = try JSONEncoder().encode(progress)
        var object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: data) as? [String: Any]
        )
        object.removeValue(forKey: "workshop")
        object.removeValue(forKey: "outfit")
        if var settings = object["settings"] as? [String: Any] {
            settings.removeValue(forKey: "musicEnabled")
            object["settings"] = settings
        }
        let legacyData = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(AppProgress.self, from: legacyData)
        XCTAssertEqual(decoded.rewards.coins, 7)
        XCTAssertEqual(decoded.rewards.completedSessions, 7)
        XCTAssertEqual(decoded.settings.mode, .twoMinutes)
        XCTAssertFalse(decoded.settings.voiceEnabled)
        XCTAssertFalse(decoded.settings.soundEnabled)
        XCTAssertTrue(decoded.settings.musicEnabled)
        XCTAssertEqual(decoded.workshop, WorkshopState())
        XCTAssertEqual(decoded.outfit, MiloOutfit())
    }

    // A6
    func testMusicSettingRoundTripsThroughTheStore() throws {
        let suiteName = "AppSettingsTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = UserDefaultsProgressStore(defaults: defaults)

        var progress = AppProgress()
        progress.settings.musicEnabled = false
        try store.save(progress)
        XCTAssertEqual(try store.load().settings.musicEnabled, false)

        store.reset()
        XCTAssertEqual(try store.load().settings.musicEnabled, true)
    }

    func testPuzzleGridSizeDefaultsAndToleratesInvalidValues() throws {
        XCTAssertEqual(AppSettings().puzzleGridSize, 8)
        XCTAssertEqual(AppSettings(puzzleGridSize: 6).puzzleGridSize, 6)
        XCTAssertEqual(AppSettings(puzzleGridSize: 5).puzzleGridSize, 8)

        let legacy = try JSONDecoder().decode(AppSettings.self, from: Data("{}".utf8))
        XCTAssertEqual(legacy.puzzleGridSize, 8)

        let invalid = try JSONDecoder().decode(
            AppSettings.self, from: Data(#"{"puzzleGridSize":5}"#.utf8))
        XCTAssertEqual(invalid.puzzleGridSize, 8)
    }
}
