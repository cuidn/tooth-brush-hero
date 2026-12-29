import BrushCore
import SwiftUI

/// The mood of Milo, the tooth mascot.
enum MascotMood {
    case happy
    case proud
    case brushing
    case celebrating
}

/// The tooth silhouette, drawn in a 100x100 coordinate system. The same
/// outline is used by the app icon generator script.
struct ToothShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(
                x: rect.minX + x / 100 * rect.width,
                y: rect.minY + y / 100 * rect.height
            )
        }

        var path = Path()
        path.move(to: p(50, 16))
        path.addCurve(to: p(84, 32), control1: p(62, 6), control2: p(84, 10))
        path.addCurve(to: p(76, 72), control1: p(84, 48), control2: p(78, 60))
        path.addCurve(to: p(62, 88), control1: p(74, 84), control2: p(68, 90))
        path.addCurve(to: p(50, 62), control1: p(56, 86), control2: p(54, 74))
        path.addCurve(to: p(38, 88), control1: p(46, 74), control2: p(44, 86))
        path.addCurve(to: p(24, 72), control1: p(32, 90), control2: p(26, 84))
        path.addCurve(to: p(16, 32), control1: p(22, 60), control2: p(16, 48))
        path.addCurve(to: p(50, 16), control1: p(16, 10), control2: p(38, 6))
        path.closeSubpath()
        return path
    }
}

/// A downward-curving smile (∪). Rotate by 180° for closed happy eyes (∩).
struct SmileArc: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY),
            control: CGPoint(x: rect.midX, y: rect.maxY)
        )
        return path
    }
}

/// Milo: a friendly tooth drawn entirely with SwiftUI shapes.
struct ToothMascot: View {
    var mood: MascotMood = .happy
    var size: CGFloat = 160
    /// Milo's outfit (v1.4); the default keeps the classic helmet look.
    var outfit: MiloOutfit = MiloOutfit()
    /// Wardrobe thumbnails pass `false` to disable the idle bobbing.
    var animated: Bool = true

    @Environment(\.appReduceMotion) private var reduceMotion
    @State private var bobbing = false

    var body: some View {
        ZStack {
            if outfit.back != .none {
                MiloCloakView(gear: outfit.back, size: size)
            }

            ToothShape()
                .fill(
                    LinearGradient(
                        colors: [Color.white, Color(red: 0.99, green: 0.955, blue: 0.86)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    ToothShape()
                        .stroke(Color.terracotta.opacity(0.20), lineWidth: max(1.5, size * 0.018))
                )
                .shadow(color: Color.ink.opacity(0.14), radius: size * 0.06, x: 0, y: size * 0.05)

            MiloHeadgearView(headgear: outfit.head, size: size)

            face

            if outfit.extra == .shield {
                MiloShieldView(size: size)
                    .rotationEffect(.degrees(-10))
                    .position(x: size * 0.135, y: size * 0.625)
            }

            if outfit.extra == .eagleStandard {
                MiloEagleStandardView(size: size)
                    .position(x: size * 0.84, y: size * 0.5)
            }

            if mood == .proud || mood == .celebrating {
                sparkles
            }
        }
        .frame(width: size, height: size)
        .offset(y: (animated && !reduceMotion) ? (bobbing ? -size * 0.035 : size * 0.01) : 0)
        .animation(
            reduceMotion ? nil : .easeInOut(duration: 1.5).repeatForever(autoreverses: true),
            value: bobbing
        )
        .onAppear {
            if animated && !reduceMotion { bobbing = true }
        }
        .accessibilityHidden(true)
    }

    // MARK: - Face

    private var face: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Circle()
                    .fill(Color.terracottaLight.opacity(0.32))
                    .frame(width: w * 0.12, height: w * 0.12)
                    .position(x: w * 0.30, y: h * 0.53)
                Circle()
                    .fill(Color.terracottaLight.opacity(0.32))
                    .frame(width: w * 0.12, height: w * 0.12)
                    .position(x: w * 0.70, y: h * 0.53)

                if mood == .celebrating {
                    closedEye
                        .position(x: w * 0.385, y: h * 0.41)
                    closedEye
                        .position(x: w * 0.615, y: h * 0.41)
                } else {
                    openEye(width: w)
                        .position(x: w * 0.385, y: h * 0.41)
                    openEye(width: w)
                        .position(x: w * 0.615, y: h * 0.41)
                }

                mouth(width: w, height: h)
                    .position(x: w * 0.5, y: h * 0.58)
            }
        }
        .frame(width: size, height: size)
    }

    private func openEye(width: CGFloat) -> some View {
        let eyeW = max(4, width * 0.085)
        let eyeH = max(6, width * 0.105)
        return ZStack(alignment: .topLeading) {
            Ellipse()
                .fill(Color.ink)
                .frame(width: eyeW, height: eyeH)
            Circle()
                .fill(Color.white)
                .frame(width: eyeW * 0.36, height: eyeW * 0.36)
                .offset(x: eyeW * 0.18, y: eyeH * 0.18)
        }
        .frame(width: eyeW, height: eyeH)
    }

    private var closedEye: some View {
        SmileArc()
            .stroke(Color.ink, style: StrokeStyle(lineWidth: max(2, size * 0.022), lineCap: .round))
            .frame(width: max(8, size * 0.085), height: max(4, size * 0.05))
            .rotationEffect(.degrees(180))
    }

    @ViewBuilder
    private func mouth(width: CGFloat, height: CGFloat) -> some View {
        switch mood {
        case .happy, .proud:
            SmileArc()
                .stroke(Color.ink, style: StrokeStyle(lineWidth: max(2, width * 0.024), lineCap: .round))
                .frame(width: width * 0.22, height: height * 0.09)
                .offset(y: height * 0.03)
        case .brushing:
            Ellipse()
                .fill(Color.ink)
                .frame(width: width * 0.13, height: height * 0.11)
                .overlay(
                    Ellipse()
                        .fill(Color.terracottaLight.opacity(0.85))
                        .frame(width: width * 0.07, height: height * 0.045)
                        .offset(y: height * 0.015)
                )
        case .celebrating:
            ZStack {
                Ellipse()
                    .fill(Color.ink)
                Ellipse()
                    .fill(Color.terracottaLight)
                    .frame(width: width * 0.18, height: height * 0.08)
                    .offset(y: height * 0.055)
            }
            .frame(width: width * 0.26, height: height * 0.17)
            .clipShape(Ellipse())
        }
    }

    // MARK: - Sparkles

    private var sparkles: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                Image(systemName: "sparkles")
                    .font(Typography.fixed(size: w * 0.12, weight: .bold))
                    .foregroundStyle(Color.gold)
                    .position(x: w * 0.92, y: h * 0.18)
                Image(systemName: "sparkles")
                    .font(Typography.fixed(size: w * 0.08, weight: .bold))
                    .foregroundStyle(Color.laurel)
                    .position(x: w * 0.07, y: h * 0.30)
                Image(systemName: "sparkles")
                    .font(Typography.fixed(size: w * 0.08, weight: .bold))
                    .foregroundStyle(Color.gold)
                    .position(x: w * 0.86, y: h * 0.80)
                Image(systemName: "sparkles")
                    .font(Typography.fixed(size: w * 0.07, weight: .bold))
                    .foregroundStyle(Color.terracotta)
                    .position(x: w * 0.12, y: h * 0.82)
            }
        }
        .frame(width: size, height: size)
    }
}
