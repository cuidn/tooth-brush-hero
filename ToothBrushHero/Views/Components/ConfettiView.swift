import SwiftUI

/// One falling confetti piece. All values are deterministic so the animation
/// looks the same on every run and needs no external assets.
struct ConfettiPiece {
    let x: CGFloat
    let offset: Double
    let speed: Double
    let sway: CGFloat
    let swaySpeed: Double
    let phase: Double
    let rotationSpeed: Double
    let size: CGSize
    let cornerRadius: CGFloat
    let color: Color

    static func makePieces(count: Int, seed: UInt64 = 0x5EED) -> [ConfettiPiece] {
        var state = seed
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double((state >> 33) & 0xFFFF) / Double(0xFFFF)
        }
        let colors: [Color] = [
            Color.gold, Color.laurel, Color.terracottaLight, Color.terracotta, Color.white, Color.imperialPurple,
        ]
        return (0..<count).map { _ in
            ConfettiPiece(
                x: CGFloat(next()),
                offset: next(),
                speed: 0.12 + next() * 0.14,
                sway: CGFloat(10 + next() * 30),
                swaySpeed: 0.8 + next() * 2.0,
                phase: next() * 6.283,
                rotationSpeed: (next() - 0.5) * 6.0,
                size: CGSize(width: 7 + next() * 8, height: 10 + next() * 12),
                cornerRadius: 2,
                color: colors[Int(next() * Double(colors.count)) % colors.count]
            )
        }
    }
}

/// Falling confetti drawn with a `Canvas` and driven by `TimelineView`.
///
/// The burst is finite (`duration`, 8 s by default) so the celebration
/// screen stops redrawing frames after the initial celebration (#11), and
/// it is skipped entirely when Reduce Motion is on (#9).
struct ConfettiView: View {
    var duration: TimeInterval = 8
    private let pieces: [ConfettiPiece] = ConfettiPiece.makePieces(count: 64)

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isFinished = false

    var body: some View {
        Group {
            if reduceMotion || isFinished {
                Color.clear
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    Canvas { context, size in
                        let time = timeline.date.timeIntervalSinceReferenceDate
                        for piece in pieces {
                            let progress = (time * piece.speed + piece.offset)
                                .truncatingRemainder(dividingBy: 1.0)
                            let x =
                                piece.x * size.width
                                + sin(time * piece.swaySpeed + piece.phase) * piece.sway
                            let y = -40 + progress * (size.height + 80)

                            let rect = CGRect(
                                x: -piece.size.width / 2,
                                y: -piece.size.height / 2,
                                width: piece.size.width,
                                height: piece.size.height
                            )
                            var transform = CGAffineTransform(translationX: x, y: y)
                            transform = transform.rotated(by: time * piece.rotationSpeed + piece.phase)
                            let path = Path(roundedRect: rect, cornerRadius: piece.cornerRadius)
                                .applying(transform)
                            context.fill(path, with: .color(piece.color))
                        }
                    }
                }
            }
        }
        .task {
            guard !reduceMotion else { return }
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            isFinished = true
        }
        .accessibilityHidden(true)
    }
}
