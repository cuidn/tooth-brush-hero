import Foundation

/// Parsed launch-time overrides for UI tests and screenshots.
///
/// Everything here is compiled into **Debug builds only** (#22): a Release
/// build ignores `ZP_UI_TEST_*` environment variables completely and cannot
/// be made to reset progress, grant rewards, shorten zones or skip animations.
struct LaunchOptions: Equatable {
    var resetProgress: Bool = false
    var seedWardrobe: Bool = false
    var zoneSecondsOverride: Double?
    /// UI-test fast mode (`ZP_UI_TEST_FAST=1`): forces Reduce Motion so XCTest
    /// does not wait for animations to go idle, and shortens the celebration
    /// delay. Normal-animation behavior is covered by a dedicated smoke test.
    var fastMode: Bool = false
    /// `ZP_UI_TEST_SKIP_ONBOARDING=1`: marks the first-run intro as seen so UI
    /// tests that are not about the intro start on Home (#6).
    var skipOnboarding: Bool = false
    /// `ZP_UI_TEST_SEED_PUZZLE_LAST=1`: start with a 4x4 Arena puzzle that has
    /// only its last tile left, so UI tests can complete it quickly (#47).
    var seedPuzzleLast: Bool = false

    static func current(processInfo: ProcessInfo = .processInfo) -> LaunchOptions {
        #if DEBUG
            let environment = processInfo.environment
            return LaunchOptions(
                resetProgress: environment["ZP_UI_TEST_RESET"] == "1",
                seedWardrobe: environment["ZP_UI_TEST_SEED_WARDROBE"] == "1",
                zoneSecondsOverride: environment["ZP_UI_TEST_ZONE_SECONDS"].flatMap { Double($0) },
                fastMode: environment["ZP_UI_TEST_FAST"] == "1",
                skipOnboarding: environment["ZP_UI_TEST_SKIP_ONBOARDING"] == "1",
                seedPuzzleLast: environment["ZP_UI_TEST_SEED_PUZZLE_LAST"] == "1"
            )
        #else
            _ = processInfo
            return LaunchOptions()
        #endif
    }
}
