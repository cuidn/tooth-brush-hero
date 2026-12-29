import BrushCore
import SwiftUI

/// The circular trophy medallion used in the reward album, the celebration
/// card and the mosaic workshop.
struct BadgeMedallion: View {
    let badge: BadgeID
    var unlocked: Bool = true
    var size: CGFloat = 60
    /// Draws the golden ring around unlocked medallions.
    var ringed: Bool = false

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    unlocked
                        ? AnyShapeStyle(
                            LinearGradient(
                                colors: badge.colors,
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        : AnyShapeStyle(Color.ink.opacity(0.07))
                )
            Image(systemName: unlocked ? badge.symbol : "lock.fill")
                .font(Typography.fixed(size: size * 0.40, weight: .bold))
                .foregroundStyle(unlocked ? Color.white : Color.textTertiary)
        }
        .frame(width: size, height: size)
        .overlay {
            if ringed {
                Circle()
                    .strokeBorder(
                        unlocked ? Color.gold : Color.clear,
                        lineWidth: max(2, size * 0.045)
                    )
                    .frame(width: size + 6, height: size + 6)
            }
        }
        .accessibilityHidden(true)
    }
}
