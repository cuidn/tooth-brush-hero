import Foundation

/// Parsed launch-time overrides for UI tests and screenshots.
///
/// Everything here is compiled into **Debug builds only** (#22): a Release
/// build ignores `ZP_UI_TEST_*` environment variables completely and cannot
/// be made to reset progress, grant rewards or shorten zones.
struct LaunchOptions: Equatable {
    var resetProgress: Bool = false
    var seedWardrobe: Bool = false
    var zoneSecondsOverride: Double?

    static func current(processInfo: ProcessInfo = .processInfo) -> LaunchOptions {
        #if DEBUG
            let environment = processInfo.environment
            return LaunchOptions(
                resetProgress: environment["ZP_UI_TEST_RESET"] == "1",
                seedWardrobe: environment["ZP_UI_TEST_SEED_WARDROBE"] == "1",
                zoneSecondsOverride: environment["ZP_UI_TEST_ZONE_SECONDS"].flatMap { Double($0) }
            )
        #else
            _ = processInfo
            return LaunchOptions()
        #endif
    }
}
