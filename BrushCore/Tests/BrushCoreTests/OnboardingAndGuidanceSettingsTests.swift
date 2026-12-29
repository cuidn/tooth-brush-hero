import XCTest

@testable import BrushCore

/// First-run onboarding flag and the parent re-brush reminder setting (#6).
final class OnboardingAndGuidanceSettingsTests: XCTestCase {
    private func json(_ object: [String: Any]) throws -> Data {
        try JSONSerialization.data(withJSONObject: object)
    }

    func testFreshProgressHasNotSeenOnboarding() {
        XCTAssertFalse(AppProgress().onboardingCompleted)
    }

    func testOnboardingFlagRoundTrips() throws {
        var progress = AppProgress()
        progress.onboardingCompleted = true
        let decoded = try JSONDecoder().decode(AppProgress.self, from: JSONEncoder().encode(progress))
        XCTAssertTrue(decoded.onboardingCompleted)
    }

    func testLegacySaveWithoutTheFlagAndNoSessionsStillShowsOnboarding() throws {
        let decoded = try JSONDecoder().decode(AppProgress.self, from: json(["schemaVersion": 2]))
        XCTAssertFalse(decoded.onboardingCompleted)
    }

    func testLegacySaveOfAnExistingPlayerSkipsOnboarding() throws {
        var progress = AppProgress()
        progress.rewards.completedSessions = 5
        let data = try JSONEncoder().encode(progress)
        var object = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "onboardingCompleted")
        let decoded = try JSONDecoder().decode(AppProgress.self, from: json(object))
        XCTAssertTrue(decoded.onboardingCompleted, "players of earlier versions must not see the intro")
    }

    func testExplicitFalseIsKeptEvenWithSessions() throws {
        var progress = AppProgress()
        progress.rewards.completedSessions = 5
        progress.onboardingCompleted = false
        let decoded = try JSONDecoder().decode(AppProgress.self, from: JSONEncoder().encode(progress))
        XCTAssertFalse(decoded.onboardingCompleted, "replaying the intro from Settings must persist")
    }

    func testCorruptFlagFallsBackWithoutInvalidatingTheSave() throws {
        let decoded = try JSONDecoder().decode(
            AppProgress.self,
            from: json(["schemaVersion": 2, "onboardingCompleted": "yes"])
        )
        XCTAssertFalse(decoded.onboardingCompleted)
    }

    func testRebrushReminderDefaultsToOffAndRoundTrips() throws {
        XCTAssertFalse(AppSettings().rebrushReminder)
        let settings = AppSettings(rebrushReminder: true)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: JSONEncoder().encode(settings))
        XCTAssertTrue(decoded.rebrushReminder)
    }

    func testOldSettingsWithoutTheReminderKeyDecodeAsOff() throws {
        let decoded = try JSONDecoder().decode(
            AppSettings.self,
            from: json(["mode": "twoMinutes", "voiceEnabled": false])
        )
        XCTAssertFalse(decoded.rebrushReminder)
        XCTAssertEqual(decoded.mode, .twoMinutes)
        XCTAssertFalse(decoded.voiceEnabled)
    }
}
