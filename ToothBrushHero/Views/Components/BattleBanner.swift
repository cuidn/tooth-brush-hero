import SwiftUI

/// A short-lived story banner ("Verteidige Tor 1!", "Tor 2 befreit!").
/// Purely informational; it never intercepts touches.
struct BattleBanner: View {
    let text: String
    var icon: String = "flag.fill"

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .scaledFont(16, weight: .bold)
                .foregroundStyle(Color.gold)
            Text(text)
                .scaledFont(17, weight: .heavy, design: .rounded)
                .foregroundStyle(Color.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 10)
        .background(Color.white, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.gold.opacity(0.85), lineWidth: 2)
        )
        .shadow(color: Color.ink.opacity(0.2), radius: 12, x: 0, y: 5)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("battleBanner")
    }
}
