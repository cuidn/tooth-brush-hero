import SwiftUI

/// A golden Roman triumphal arch used as a decorative background element
/// on the celebration screen.
struct TriumphArch: View {
    var size: CGFloat = 280
    var opacity: Double = 0.18

    var body: some View {
        ZStack {
            TriumphArchShape()
                .fill(
                    LinearGradient(
                        colors: [Color.goldLight, Color.gold],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    style: FillStyle(eoFill: true)
                )
            Text("SPQR")
                .font(Typography.fixed(size: size * 0.085, weight: .heavy, design: .serif))
                .foregroundStyle(Color.bronzeDeep)
                .offset(y: -size * 0.248)
        }
        .frame(width: size, height: size * 0.62)
        .opacity(opacity)
        .accessibilityHidden(true)
    }
}

/// Silhouette of a three-arched Roman triumphal arch (attic + piers, with
/// three arched openings cut out via the even-odd fill rule).
private struct TriumphArchShape: Shape {
    func path(in rect: CGRect) -> Path {
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height)
        }

        var path = Path()
        // Outer silhouette: wide attic on top, slightly inset body below.
        path.move(to: point(0, 0))
        path.addLine(to: point(1, 0))
        path.addLine(to: point(1, 0.20))
        path.addLine(to: point(0.97, 0.20))
        path.addLine(to: point(0.97, 1.0))
        path.addLine(to: point(0.03, 1.0))
        path.addLine(to: point(0.03, 0.20))
        path.addLine(to: point(0, 0.20))
        path.closeSubpath()

        // Three arched openings. The rounded rectangle extends below the
        // arch so its bottom corners fall outside and the opening ends flat
        // at the base; the top corners form the semicircular arch.
        let openings: [(centerX: CGFloat, width: CGFloat, top: CGFloat)] = [
            (0.27, 0.16, 0.46),
            (0.50, 0.26, 0.34),
            (0.73, 0.16, 0.46),
        ]
        for opening in openings {
            let width = opening.width * rect.width
            let radius = width / 2
            let top = rect.minY + opening.top * rect.height
            let bottom = rect.maxY + radius
            let frame = CGRect(
                x: rect.minX + opening.centerX * rect.width - radius,
                y: top,
                width: width,
                height: bottom - top
            )
            path.addPath(Path(roundedRect: frame, cornerRadius: radius))
        }
        return path
    }
}
