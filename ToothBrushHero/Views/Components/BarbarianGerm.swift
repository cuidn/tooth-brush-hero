import SwiftUI

/// A cute barbarian bacterium guarding one Roman gate. It wobbles while the
/// gate is still unconquered and shrinks as the child brushes that zone.
struct BarbarianGerm: View {
    var size: CGFloat = 24
    /// 1 = full strength, 0 = almost driven out (clamped to 0.1...1).
    var strength: Double = 1

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var wobbling = false

    var body: some View {
        let clamped = min(1, max(0.1, strength))
        ZStack {
            // Two little horns.
            Capsule()
                .fill(Color.ivory)
                .frame(width: size * 0.13, height: size * 0.30)
                .rotationEffect(.degrees(-26))
                .offset(x: -size * 0.22, y: -size * 0.28)
            Capsule()
                .fill(Color.ivory)
                .frame(width: size * 0.13, height: size * 0.30)
                .rotationEffect(.degrees(26))
                .offset(x: size * 0.22, y: -size * 0.28)

            // Blob body.
            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [Color.germGreen, Color.germGreenDark],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: size * 0.86, height: size * 0.74)
                .overlay(
                    Ellipse()
                        .strokeBorder(Color.germGreenDark, lineWidth: max(0.8, size * 0.045))
                        .frame(width: size * 0.86, height: size * 0.74)
                )
                .offset(y: size * 0.05)

            // Eyes.
            eye
                .offset(x: -size * 0.18, y: -size * 0.02)
            eye
                .offset(x: size * 0.18, y: -size * 0.02)

            // Angry little eyebrows.
            Capsule()
                .fill(Color.germGreenDark)
                .frame(width: size * 0.20, height: size * 0.055)
                .rotationEffect(.degrees(20))
                .offset(x: -size * 0.18, y: -size * 0.17)
            Capsule()
                .fill(Color.germGreenDark)
                .frame(width: size * 0.20, height: size * 0.055)
                .rotationEffect(.degrees(-20))
                .offset(x: size * 0.18, y: -size * 0.17)

            // Grumpy mouth.
            SmileArc()
                .stroke(
                    Color.ink.opacity(0.75),
                    style: StrokeStyle(lineWidth: max(1, size * 0.06), lineCap: .round)
                )
                .frame(width: size * 0.26, height: size * 0.11)
                .rotationEffect(.degrees(180))
                .offset(y: size * 0.24)
        }
        .frame(width: size, height: size)
        .scaleEffect(0.55 + 0.45 * clamped)
        .opacity(0.25 + 0.75 * clamped)
        .rotationEffect(.degrees(reduceMotion ? 0 : (wobbling ? 6 : -6)))
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.55).repeatForever(autoreverses: true)) {
                wobbling = true
            }
        }
        .accessibilityHidden(true)
    }

    private var eye: some View {
        ZStack {
            Circle()
                .fill(Color.white)
                .frame(width: size * 0.20, height: size * 0.20)
            Circle()
                .fill(Color.ink)
                .frame(width: size * 0.09, height: size * 0.09)
                .offset(y: size * 0.02)
        }
    }
}
