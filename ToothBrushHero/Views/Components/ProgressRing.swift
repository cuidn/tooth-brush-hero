import SwiftUI

/// A circular progress ring with a soft gradient stroke.
struct ProgressRing: View {
    let progress: Double
    var lineWidth: CGFloat = 24

    var body: some View {
        ZStack {
            Circle()
                .fill(Color.white.opacity(0.65))
                .shadow(color: Color.terracotta.opacity(0.10), radius: 18, x: 0, y: 8)
            Circle()
                .stroke(Color.terracotta.opacity(0.12), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(1, max(0, progress)))
                .stroke(
                    AngularGradient(
                        gradient: Gradient(colors: [
                            Color.gold,
                            Color.terracotta,
                            Color.terracottaDeep,
                            Color.gold,
                        ]),
                        center: .center
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .shadow(color: Color.terracotta.opacity(0.25), radius: 6, x: 0, y: 2)
        }
        .accessibilityHidden(true)
    }
}
