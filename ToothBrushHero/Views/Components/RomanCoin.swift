import SwiftUI

/// A small laurel wreath made from the SF Symbols "laurel.leading" and
/// "laurel.trailing" (available since iOS 16).
struct LaurelWreath: View {
    var size: CGFloat = 32
    var color: Color = Color.gold
    var weight: Font.Weight = .bold

    var body: some View {
        HStack(spacing: -size * 0.14) {
            Image(systemName: "laurel.leading")
            Image(systemName: "laurel.trailing")
        }
        .font(Typography.fixed(size: size, weight: weight))
        .foregroundStyle(color)
        .accessibilityHidden(true)
    }
}

/// An ancient Roman coin: a golden denarius with a beaded rim, a laurel
/// wreath, Milo the tooth in the middle and the letters SPQR.
struct RomanCoin: View {
    var size: CGFloat = 64
    /// Hide the tiny SPQR lettering when the coin is very small.
    var showsLettering: Bool = true

    var body: some View {
        ZStack {
            // Warm gold coin body.
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Color.goldLight, Color.gold, Color.bronze],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Beaded outer rim.
            ForEach(0..<20, id: \.self) { index in
                Circle()
                    .fill(Color.goldLight.opacity(0.85))
                    .frame(width: size * 0.045, height: size * 0.045)
                    .offset(y: -size * 0.445)
                    .rotationEffect(.degrees(Double(index) / 20 * 360))
            }

            Circle()
                .strokeBorder(Color.bronzeDeep.opacity(0.65), lineWidth: max(1, size * 0.035))
            Circle()
                .strokeBorder(Color.bronzeDeep.opacity(0.4), lineWidth: max(1, size * 0.024))
                .padding(size * 0.14)

            // Laurel wreath flanking the tooth.
            HStack(spacing: -size * 0.13) {
                Image(systemName: "laurel.leading")
                Image(systemName: "laurel.trailing")
            }
            .font(Typography.fixed(size: size * 0.52, weight: .bold))
            .foregroundStyle(Color.bronzeDeep.opacity(0.8))

            // Milo's little tooth silhouette embossed in ivory.
            ToothShape()
                .fill(Color(red: 1.0, green: 0.955, blue: 0.85))
                .overlay(
                    ToothShape()
                        .stroke(Color.bronzeDeep.opacity(0.35), lineWidth: max(0.6, size * 0.012))
                )
                .frame(width: size * 0.34, height: size * 0.34)
                .offset(y: -size * 0.02)

            if showsLettering, size >= 36 {
                Text("SPQR")
                    .font(Typography.fixed(size: size * 0.145, weight: .heavy, design: .serif))
                    .foregroundStyle(Color.bronzeDeep.opacity(0.8))
                    .offset(y: size * 0.30)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Color.ink.opacity(0.22), radius: size * 0.10, x: 0, y: size * 0.06)
        .accessibilityHidden(true)
    }
}
