import XCTest

@testable import BrushCore

final class ProgressStoreTests: XCTestCase {
    private var suiteName: String!
    private var defaults: UserDefaults!
    private var store: UserDefaultsProgressStore!

    override func setUp() {
        super.setUp()
        suiteName = "BrushCoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
        store = UserDefaultsProgressStore(defaults: defaults, now: { Date(timeIntervalSince1970: 1_700_000_000) })
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        store = nil
        defaults = nil
        suiteName = nil
        super.tearDown()
    }

    // P1
    func testEmptyStoreReturnsDefaults() throws {
        let progress = try store.load()
        XCTAssertEqual(progress, AppProgress())
        XCTAssertEqual(progress.rewards.coins, 0)
        XCTAssertEqual(progress.settings.mode, .threeMinutes)
        XCTAssertTrue(progress.settings.voiceEnabled)
        XCTAssertTrue(progress.settings.soundEnabled)
        XCTAssertTrue(progress.settings.musicEnabled)
    }

    // P2
    func testSaveAndLoadRoundTrip() throws {
        var progress = AppProgress()
        progress.rewards = RewardState(
            coins: 7,
            completedSessions: 5,
            currentStreak: 3,
            bestStreak: 4,
            lastCompletedDay: TestSupport.day(2025, 5, 12),
            completedDays: [
                TestSupport.day(2025, 5, 8),
                TestSupport.day(2025, 5, 9),
                TestSupport.day(2025, 5, 12),
            ],
            sessionsByDay: [
                TestSupport.day(2025, 5, 12): 2,
                TestSupport.day(2025, 5, 9): 1,
            ],
            unlockedBadges: [.ersteBuerste, .doppelPutzer, .dreiTage]
        )
        progress.settings = AppSettings(mode: .twoMinutes, voiceEnabled: false, soundEnabled: false)

        try store.save(progress)
        let loaded = try store.load()
        XCTAssertEqual(loaded, progress)
        XCTAssertEqual(loaded.rewards.sessionsByDay[TestSupport.day(2025, 5, 12)], 2)
        XCTAssertEqual(loaded.settings.mode, .twoMinutes)
        XCTAssertFalse(loaded.settings.voiceEnabled)
        XCTAssertFalse(loaded.settings.soundEnabled)
    }

    // P3 — corrupt payloads no longer silently become defaults (#13).
    func testCorruptedDataThrowsAndKeepsBackup() throws {
        let raw = Data("not valid json".utf8)
        defaults.set(raw, forKey: UserDefaultsProgressStore.defaultKey)

        XCTAssertThrowsError(try store.load()) { error in
            guard case ProgressStoreError.corruptPayload(let backupKey) = error else {
                return XCTFail("Expected corruptPayload, got \(error)")
            }
            XCTAssertTrue(backupKey.hasPrefix(UserDefaultsProgressStore.defaultKey + ".corrupt."))
            XCTAssertEqual(self.defaults.data(forKey: backupKey), raw, "Raw payload must be preserved")
        }
        // The original blob is left untouched until the next explicit save.
        XCTAssertEqual(defaults.data(forKey: UserDefaultsProgressStore.defaultKey), raw)

        // Binary garbage behaves the same way.
        let binary = Data([0x00, 0xFF, 0x11])
        defaults.set(binary, forKey: UserDefaultsProgressStore.defaultKey)
        XCTAssertThrowsError(try store.load()) { error in
            guard case ProgressStoreError.corruptPayload(let backupKey) = error else {
                return XCTFail("Expected corruptPayload, got \(error)")
            }
            XCTAssertEqual(self.defaults.data(forKey: backupKey), binary)
        }
    }

    // P4
    func testResetRestoresDefaults() throws {
        var progress = AppProgress()
        progress.rewards.coins = 10
        progress.settings.mode = .twoMinutes
        try store.save(progress)
        XCTAssertEqual(try store.load().rewards.coins, 10)

        store.reset()
        XCTAssertEqual(try store.load(), AppProgress())
    }

    func testResetRemovesOnlyThisStoresRecoveryCopies() throws {
        let key = UserDefaultsProgressStore.defaultKey
        let otherKey = key + ".other"
        let otherStore = UserDefaultsProgressStore(defaults: defaults, key: otherKey)
        let raw = Data(#"{"rewards":{"coins":10},"workshop":false}"#.utf8)
        defaults.set(raw, forKey: key)
        defaults.set(raw, forKey: otherKey)
        defaults.set(true, forKey: "unrelatedPreference")

        XCTAssertThrowsError(try store.load())
        XCTAssertThrowsError(try otherStore.load())
        let prefix = key + UserDefaultsProgressStore.corruptBackupMarker
        let otherPrefix = otherKey + UserDefaultsProgressStore.corruptBackupMarker
        let backup = try XCTUnwrap(defaults.dictionaryRepresentation().keys.first { $0.hasPrefix(prefix) })
        let otherBackup = try XCTUnwrap(defaults.dictionaryRepresentation().keys.first { $0.hasPrefix(otherPrefix) })
        let extraBackup = backup + "-1"
        defaults.set(raw, forKey: extraBackup)

        store.reset()

        XCTAssertNil(defaults.data(forKey: key))
        XCTAssertNil(defaults.data(forKey: backup))
        XCTAssertNil(defaults.data(forKey: extraBackup))
        XCTAssertEqual(defaults.data(forKey: otherKey), raw)
        XCTAssertEqual(defaults.data(forKey: otherBackup), raw)
        XCTAssertTrue(defaults.bool(forKey: "unrelatedPreference"))
    }

    // P5
    func testStoresAreIndependentByKey() throws {
        let other = UserDefaultsProgressStore(defaults: defaults, key: "other.key")
        var a = AppProgress()
        a.rewards.coins = 3
        try store.save(a)
        var b = AppProgress()
        b.rewards.coins = 9
        try other.save(b)

        XCTAssertEqual(try store.load().rewards.coins, 3)
        XCTAssertEqual(try other.load().rewards.coins, 9)
        other.reset()
        XCTAssertEqual(try store.load().rewards.coins, 3)
    }

    func testCustomKeyIsUsed() throws {
        let custom = UserDefaultsProgressStore(defaults: defaults, key: "custom.key")
        var a = AppProgress()
        a.rewards.coins = 1
        a.settings.soundEnabled = false
        try custom.save(a)
        XCTAssertNotNil(defaults.data(forKey: "custom.key"))
        XCTAssertNil(defaults.data(forKey: UserDefaultsProgressStore.defaultKey))
        XCTAssertEqual(try custom.load().settings.soundEnabled, false)
    }
}
