import SwiftUI

/// A compact white pill showing an icon, a big value and a small label.
struct StatPill<Icon: View>: View {
    let tint: Color
    let title: String
    let value: String
    var valueIdentifier: String = "statValue"
    @ViewBuilder var icon: () -> Icon

    var body: some View {
        HStack(spacing: 10) {
            icon()
                .frame(width: 42, height: 42)

            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .scaledFont(22, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
                    .accessibilityIdentifier(valueIdentifier)
                Text(title)
                    .scaledFont(12, weight: .semibold, design: .rounded, maxScale: 1.5)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity)
        .background(
            Color.white,
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .shadow(color: Color.ink.opacity(0.06), radius: 8, x: 0, y: 4)
    }
}

/// A round tinted badge with an SF Symbol, used for the streak stat.
struct TintedIcon: View {
    let systemName: String
    let tint: Color
    var size: CGFloat = 38

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(0.16))
                .frame(width: size, height: size)
            Image(systemName: systemName)
                .font(.system(size: size * 0.46, weight: .bold))
                .foregroundStyle(tint)
        }
        .frame(width: 42, height: 42)
    }
}
