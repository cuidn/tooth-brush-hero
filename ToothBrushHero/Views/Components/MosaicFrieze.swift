import SwiftUI

/// The Roman mosaic frieze that fills in gate by gate while brushing.
///
/// The artwork (`MosaicFrieze` asset, 4:1) is split into one column per gate.
/// Unrevealed columns are covered by dark mosaic panels; each liberated gate
/// reveals its piece with a soft cross-fade.
struct MosaicFrieze: View {
    let gateCount: Int
    let conqueredCount: Int
    var activeGateIndex: Int? = nil

    private var clampedGates: Int { max(1, gateCount) }
    private var revealed: Int { min(clampedGates, max(0, conqueredCount)) }

    var body: some View {
        Image("MosaicFrieze")
            .resizable()
            .aspectRatio(4, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(Color.gold.opacity(0.85), lineWidth: 2)
            )
            .overlay {
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        ForEach(0..<clampedGates, id: \.self) { index in
                            ZStack {
                                Color.clear
                                if index >= revealed {
                                    MosaicCover(isActive: index == activeGateIndex)
                                        .transition(.opacity)
                                }
                            }
                            .frame(
                                width: geo.size.width / CGFloat(clampedGates),
                                height: geo.size.height
                            )
                        }
                    }
                }
                .allowsHitTesting(false)
            }
            .animation(.easeInOut(duration: 0.55), value: revealed)
            .shadow(color: Color.ink.opacity(0.18), radius: 10, x: 0, y: 5)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                String(format: String(localized: "Your mosaic: %d of %d pieces complete"), revealed, clampedGates)
            )
            .accessibilityIdentifier("mosaicFrieze")
    }
}

/// Dark tesserae cover for a mosaic piece that has not been revealed yet.
private struct MosaicCover: View {
    var isActive: Bool = false

    var body: some View {
        Canvas { context, size in
            let cell: CGFloat = 7
            let cols = max(1, Int(ceil(size.width / cell)))
            let rows = max(1, Int(ceil(size.height / cell)))
            for row in 0..<rows {
                for col in 0..<cols {
                    let variation = Double((row * 31 + col * 17) % 5) / 5.0
                    let color = Color(
                        red: 0.24 + 0.05 * variation,
                        green: 0.17 + 0.03 * variation,
                        blue: 0.12 + 0.02 * variation
                    )
                    let rect = CGRect(
                        x: CGFloat(col) * cell + 0.6,
                        y: CGFloat(row) * cell + 0.6,
                        width: cell - 1.2,
                        height: cell - 1.2
                    )
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: 1),
                        with: .color(color)
                    )
                }
            }
        }
        .overlay(
            Rectangle()
                .strokeBorder(Color.gold.opacity(isActive ? 0.9 : 0.0), lineWidth: 2)
        )
        .overlay {
            Image(systemName: isActive ? "shield.fill" : "lock.fill")
                .font(Typography.fixed(size: 14, weight: .bold))
                .foregroundStyle(Color.ivory.opacity(isActive ? 0.95 : 0.5))
                .shadow(color: Color.ink.opacity(0.4), radius: 2, x: 0, y: 1)
        }
        .accessibilityHidden(true)
    }
}
