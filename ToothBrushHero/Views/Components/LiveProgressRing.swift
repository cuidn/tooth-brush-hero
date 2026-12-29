import SwiftUI

/// Progress ring driven by its own `TimelineView`.
///
/// Only this small subtree is re-evaluated at animation rate; the rest of the
/// session screen updates when the orchestrator publishes a new displayed
/// second or state (#11). While paused the timeline schedule is paused, so
/// no frames are produced.
struct LiveProgressRing: View {
    let isPaused: Bool
    let progress: () -> Double

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: isPaused)) { _ in
            ProgressRing(progress: progress(), lineWidth: 24)
        }
        .accessibilityHidden(true)
    }
}
