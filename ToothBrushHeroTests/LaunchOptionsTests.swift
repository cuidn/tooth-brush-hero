import XCTest

@testable import ToothBrushHero

/// `LaunchOptions` parsing. The `ZP_UI_TEST_*` hooks exist in Debug builds only
/// (#22); unit tests run in Debug, so the Release branch is covered by
/// `scripts/ci_release_checks.sh` instead.
@MainActor
final class LaunchOptionsTests: XCTestCase {
    func testEmptyEnvironmentKeepsEveryOverrideOff() {
        XCTAssertEqual(LaunchOptions.current(processInfo: StubProcessInfo([:])), LaunchOptions())
    }

    #if DEBUG
        func testParsesAllDebugHooks() {
            let options = LaunchOptions.current(
                processInfo: StubProcessInfo([
                    "ZP_UI_TEST_RESET": "1",
                    "ZP_UI_TEST_SEED_WARDROBE": "1",
                    "ZP_UI_TEST_ZONE_SECONDS": "0.3",
                    "ZP_UI_TEST_FAST": "1",
                    "ZP_UI_TEST_SKIP_ONBOARDING": "1",
                    "ZP_UI_TEST_SEED_PUZZLE_LAST": "1",
                ])
            )
            XCTAssertTrue(options.skipOnboarding)
            XCTAssertTrue(options.seedPuzzleLast)
            XCTAssertTrue(options.resetProgress)
            XCTAssertTrue(options.seedWardrobe)
            XCTAssertEqual(options.zoneSecondsOverride, 0.3)
            XCTAssertTrue(options.fastMode)
        }

        func testOnlyTheExactValueOneEnablesAFlag() {
            let options = LaunchOptions.current(
                processInfo: StubProcessInfo([
                    "ZP_UI_TEST_RESET": "true",
                    "ZP_UI_TEST_SEED_WARDROBE": "0",
                    "ZP_UI_TEST_FAST": "yes",
                    "ZP_UI_TEST_SKIP_ONBOARDING": "true",
                    "ZP_UI_TEST_SEED_PUZZLE_LAST": "true",
                    "ZP_UI_TEST_ZONE_SECONDS": "soon",
                ])
            )
            XCTAssertEqual(options, LaunchOptions())
        }
    #endif
}
