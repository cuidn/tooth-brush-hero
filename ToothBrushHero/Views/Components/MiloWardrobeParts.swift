import BrushCore
import SwiftUI

// MARK: - Headgear

/// Draws Milo's headgear for the selected outfit.
struct MiloHeadgearView: View {
    let headgear: Headgear
    let size: CGFloat

    var body: some View {
        switch headgear {
        case .none:
            EmptyView()
        case .helmet:
            MiloLegionaryHelmet(size: size, crest: .legionary)
        case .centurionHelmet:
            MiloLegionaryHelmet(size: size, crest: .centurion)
        case .laurel:
            MiloLaurelCrown(size: size)
        }
    }
}

/// A little Roman helmet worn by Milo: gilded dome, brow band with rivets,
/// cheek guards and either the classic fan-shaped crest (legionary) or a
/// transverse brush crest (centurion).
private struct MiloLegionaryHelmet: View {
    enum CrestStyle {
        case legionary
        case centurion
    }

    let size: CGFloat
    let crest: CrestStyle

    var body: some View {
        let s = size
        ZStack {
            // Cheek guards.
            RoundedRectangle(cornerRadius: s * 0.035, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.gold, Color.bronze],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: s * 0.095, height: s * 0.19)
                .rotationEffect(.degrees(8))
                .position(x: s * 0.262, y: s * 0.30)
            RoundedRectangle(cornerRadius: s * 0.035, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.gold, Color.bronze],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: s * 0.095, height: s * 0.19)
                .rotationEffect(.degrees(-8))
                .position(x: s * 0.738, y: s * 0.30)

            crestView(s)

            // Gilded dome.
            Ellipse()
                .fill(
                    LinearGradient(
                        colors: [Color.goldLight, Color.gold, Color.bronze],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: s * 0.56, height: s * 0.27)
                .overlay(
                    Ellipse()
                        .stroke(Color.bronzeDeep.opacity(0.35), lineWidth: max(1, s * 0.012))
                        .frame(width: s * 0.56, height: s * 0.27)
                )
                .position(x: s * 0.5, y: s * 0.205)

            // Brow band with rivets.
            Capsule()
                .fill(Color.bronzeDeep.opacity(0.78))
                .frame(width: s * 0.60, height: s * 0.05)
                .position(x: s * 0.5, y: s * 0.30)
            Circle()
                .fill(Color.goldLight)
                .frame(width: s * 0.034, height: s * 0.034)
                .position(x: s * 0.40, y: s * 0.30)
            Circle()
                .fill(Color.goldLight)
                .frame(width: s * 0.034, height: s * 0.034)
                .position(x: s * 0.60, y: s * 0.30)
            Circle()
                .fill(Color.goldLight)
                .frame(width: s * 0.046, height: s * 0.046)
                .position(x: s * 0.5, y: s * 0.135)
        }
        .frame(width: s, height: s)
    }

    @ViewBuilder
    private func crestView(_ s: CGFloat) -> some View {
        switch crest {
        case .legionary:
            // Fan-shaped crest above the dome.
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.terracotta, Color.terracottaDeep],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: s * 0.10, height: s * 0.215)
                .rotationEffect(.degrees(-26))
                .position(x: s * 0.462, y: s * 0.10)
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.terracotta, Color.terracottaDeep],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: s * 0.10, height: s * 0.215)
                .rotationEffect(.degrees(26))
                .position(x: s * 0.538, y: s * 0.10)
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.terracottaLight, Color.terracottaDeep],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: s * 0.10, height: s * 0.27)
                .position(x: s * 0.5, y: s * 0.075)
            Capsule()
                .fill(Color.gold)
                .frame(width: s * 0.17, height: s * 0.045)
                .position(x: s * 0.5, y: s * 0.125)

        case .centurion:
            // Transverse brush crest (runs across the helmet).
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [Color.terracottaLight, Color.terracottaDeep],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: s * 0.50, height: s * 0.095)
                .position(x: s * 0.5, y: s * 0.085)
            Circle()
                .fill(Color.terracotta)
                .frame(width: s * 0.085, height: s * 0.085)
                .position(x: s * 0.255, y: s * 0.105)
            Circle()
                .fill(Color.terracotta)
                .frame(width: s * 0.085, height: s * 0.085)
                .position(x: s * 0.745, y: s * 0.105)
            Capsule()
                .fill(Color.gold)
                .frame(width: s * 0.20, height: s * 0.04)
                .position(x: s * 0.5, y: s * 0.128)
        }
    }
}

/// A golden laurel wreath resting on Milo's crown.
private struct MiloLaurelCrown: View {
    let size: CGFloat

    var body: some View {
        let s = size
        ZStack {
            LaurelWreath(size: s * 0.36, color: Color.gold, weight: .bold)
                .position(x: s * 0.5, y: s * 0.245)
            Capsule()
                .fill(Color.gold.opacity(0.9))
                .frame(width: s * 0.42, height: s * 0.032)
                .position(x: s * 0.5, y: s * 0.322)
        }
        .frame(width: s, height: s)
    }
}

// MARK: - Cloak

/// A cape worn behind the tooth.
struct MiloCloakView: View {
    let gear: Backgear
    let size: CGFloat

    var body: some View {
        let isPurple = gear == .purpleCloak
        CloakShape()
            .fill(
                LinearGradient(
                    colors: isPurple
                        ? [Color.imperialPurple, Color(red: 0.35, green: 0.14, blue: 0.42)]
                        : [Color.terracottaLight, Color.terracottaDeep],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .overlay(
                CloakShape()
                    .stroke(
                        isPurple ? Color.gold.opacity(0.95) : Color.terracottaDeep.opacity(0.7),
                        lineWidth: max(1.5, size * 0.02)
                    )
            )
            .frame(width: size, height: size)
    }
}

private struct CloakShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }

        var path = Path()
        path.move(to: p(0.34, 0.40))
        path.addCurve(to: p(0.06, 0.95), control1: p(0.18, 0.52), control2: p(0.02, 0.76))
        path.addCurve(to: p(0.94, 0.95), control1: p(0.30, 1.02), control2: p(0.70, 1.02))
        path.addCurve(to: p(0.66, 0.40), control1: p(0.98, 0.76), control2: p(0.82, 0.52))
        path.closeSubpath()
        return path
    }
}

// MARK: - Extra gear

/// A small Roman shield (scutum) carried at Milo's side.
struct MiloShieldView: View {
    let size: CGFloat

    var body: some View {
        let s = size
        ZStack {
            RoundedRectangle(cornerRadius: s * 0.055, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.terracottaLight, Color.terracottaDeep],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: s * 0.055, style: .continuous)
                .strokeBorder(Color.gold, lineWidth: max(1.5, s * 0.02))
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.goldLight, Color.gold],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: s * 0.12, height: s * 0.12)
                .overlay(
                    Circle().strokeBorder(Color.bronzeDeep.opacity(0.5), lineWidth: max(1, s * 0.012))
                )
            Capsule()
                .fill(Color.gold)
                .frame(width: s * 0.11, height: s * 0.03)
                .rotationEffect(.degrees(-22))
                .offset(x: -s * 0.075, y: -s * 0.025)
            Capsule()
                .fill(Color.gold)
                .frame(width: s * 0.11, height: s * 0.03)
                .rotationEffect(.degrees(22))
                .offset(x: s * 0.075, y: -s * 0.025)
        }
        .frame(width: s * 0.26, height: s * 0.36)
        .shadow(color: Color.ink.opacity(0.22), radius: s * 0.02, x: 0, y: s * 0.012)
    }
}

/// A little Roman standard (vexillum) with a golden eagle, held at Milo's side.
struct MiloEagleStandardView: View {
    let size: CGFloat

    var body: some View {
        let s = size
        ZStack(alignment: .topLeading) {
            // Pole.
            Capsule()
                .fill(Color.bronzeDeep)
                .frame(width: s * 0.028, height: s * 0.72)
                .offset(x: s * 0.02, y: s * 0.10)
            // Banner.
            RoundedRectangle(cornerRadius: s * 0.02, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color.imperialPurple, Color(red: 0.35, green: 0.14, blue: 0.42)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: s * 0.17, height: s * 0.15)
                .overlay(
                    RoundedRectangle(cornerRadius: s * 0.02, style: .continuous)
                        .strokeBorder(Color.gold, lineWidth: max(1, s * 0.016))
                )
                .overlay(
                    Image(systemName: "laurel.leading")
                        .font(Typography.fixed(size: s * 0.10, weight: .bold))
                        .foregroundStyle(Color.goldLight)
                )
                .offset(x: s * 0.035, y: s * 0.22)
            // Golden eagle medallion.
            ZStack {
                Circle()
                    .fill(
                        LinearGradient(
                            colors: [Color.goldLight, Color.gold],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Circle()
                    .strokeBorder(Color.bronzeDeep.opacity(0.45), lineWidth: max(1, s * 0.012))
                Image(systemName: "bird.fill")
                    .font(Typography.fixed(size: s * 0.072, weight: .bold))
                    .foregroundStyle(Color.ink)
            }
            .frame(width: s * 0.17, height: s * 0.17)
            .offset(x: -s * 0.06, y: s * 0.01)
        }
        .frame(width: s * 0.28, height: s * 0.82, alignment: .topLeading)
    }
}
