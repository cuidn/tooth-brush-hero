import SwiftUI

/// Progress ring driven by its own `TimelineView`.
///
/// Only this small subtree is re-evaluated at animation rate; the rest of the
/// session screen updates when the orchestrator publishes a new displayed
/// second or state (#11). While paused the timeline schedule is paused, so
/// no frames are produced.
///
/// With Reduce Motion the timeline is always paused: the ring becomes a
/// snapshot that is redrawn when the parent updates (once per displayed
/// second) instead of at 30 fps. This avoids continuous animation for users
/// who asked for less motion and lets XCTest see the app as idle.
struct LiveProgressRing: View {
    let isPaused: Bool
    let progress: () -> Double

    @Environment(\.appReduceMotion) private var reduceMotion

    /// Whether the 30 fps timeline should be paused.
    nonisolated static func isTimelinePaused(isPaused: Bool, reduceMotion: Bool) -> Bool {
        isPaused || reduceMotion
    }

    var body: some View {
        TimelineView(
            .animation(
                minimumInterval: 1.0 / 30.0,
                paused: Self.isTimelinePaused(isPaused: isPaused, reduceMotion: reduceMotion)
            )
        ) { _ in
            ProgressRing(progress: progress(), lineWidth: 24)
        }
        .accessibilityHidden(true)
    }
}
