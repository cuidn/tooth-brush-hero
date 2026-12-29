import SwiftUI

/// Decides whether the UI should reduce motion.
///
/// The system Reduce Motion setting always applies. Debug UI-test fast mode
/// (`LaunchOptions.fastMode`) forces it on as well, so animations (and the
/// XCTest idle waits they cause) are skipped without changing production
/// behavior.
enum MotionPolicy {
    static func shouldReduceMotion(system: Bool, forced: Bool) -> Bool {
        system || forced
    }
}

private struct AppReduceMotionKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Reduce Motion as resolved by `MotionPolicy` (system setting or forced
    /// by UI-test fast mode). Views read this instead of the system
    /// `accessibilityReduceMotion`, which cannot be overridden.
    var appReduceMotion: Bool {
        get { self[AppReduceMotionKey.self] }
        set { self[AppReduceMotionKey.self] = newValue }
    }
}

/// Publishes the resolved Reduce Motion value to the whole view tree. Apply
/// once at the root.
struct MotionPreference: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    let forced: Bool

    func body(content: Content) -> some View {
        content.environment(
            \.appReduceMotion,
            MotionPolicy.shouldReduceMotion(system: systemReduceMotion, forced: forced)
        )
    }
}
