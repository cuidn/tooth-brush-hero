import SwiftUI

// MARK: - Palette (Ancient Rome edition)

extension Color {
    /// Warm terracotta red, used for primary actions and the active zone.
    static let terracotta = Color(red: 182 / 255, green: 64 / 255, blue: 44 / 255)
    /// Deep terracotta for gradients, borders and pressed states.
    static let terracottaDeep = Color(red: 138 / 255, green: 43 / 255, blue: 30 / 255)
    /// Lighter terracotta for playful accents and cheeks.
    static let terracottaLight = Color(red: 217 / 255, green: 113 / 255, blue: 79 / 255)
    /// Imperial gold: coins, laurels, highlights.
    static let gold = Color(red: 224 / 255, green: 168 / 255, blue: 61 / 255)
    /// Pale gold for coin highlights.
    static let goldLight = Color(red: 246 / 255, green: 217 / 255, blue: 138 / 255)
    /// Roman bronze for rims, shadows and secondary accents.
    static let bronze = Color(red: 154 / 255, green: 107 / 255, blue: 58 / 255)
    /// Dark bronze for outlines and coin reliefs.
    static let bronzeDeep = Color(red: 110 / 255, green: 74 / 255, blue: 38 / 255)
    /// Mossy green of the barbarian bacteria (contrasts with the laurel green).
    static let germGreen = Color(red: 110 / 255, green: 140 / 255, blue: 51 / 255)
    /// Dark outline of the barbarian bacteria.
    static let germGreenDark = Color(red: 71 / 255, green: 95 / 255, blue: 33 / 255)
    /// Warm ivory for horns and small details.
    static let ivory = Color(red: 250 / 255, green: 240 / 255, blue: 212 / 255)
    /// Laurel green for completed zones and positive accents.
    static let laurel = Color(red: 79 / 255, green: 122 / 255, blue: 62 / 255)
    /// Imperial purple.
    static let imperialPurple = Color(red: 107 / 255, green: 45 / 255, blue: 123 / 255)
    /// Warm dark brown for text and icons.
    static let ink = Color(red: 46 / 255, green: 36 / 255, blue: 27 / 255)
    /// Warm marble background.
    static let marble = Color(red: 248 / 255, green: 241 / 255, blue: 226 / 255)
    /// Even lighter parchment for the middle of the background gradient.
    static let parchment = Color(red: 252 / 255, green: 247 / 255, blue: 236 / 255)

    // MARK: - Contrast-checked text tokens (#9)

    /// Secondary copy. Ink at 72 % opacity keeps >= 4.5:1 on white, marble
    /// and parchment (verified by `ContrastTests`).
    static let textSecondary = Color.ink.opacity(0.72)
    /// Muted metadata (versions, hints, locked labels); 68 % still passes
    /// WCAG AA for small text on all light backgrounds used by the app.
    static let textTertiary = Color.ink.opacity(0.68)
    /// Error / warning copy on light cards: deep terracotta (8.6:1 on white).
    static let textAlert = Color.terracottaDeep
}

// MARK: - Shared background

/// Warm marble gradient with faint Roman motifs: a temple and a laurel wreath.
struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.marble, Color.parchment, Color.white],
                startPoint: .top,
                endPoint: .bottom
            )
            Image(systemName: "building.columns.fill")
                .font(.system(size: 230, weight: .regular))
                .foregroundStyle(Color.terracotta.opacity(0.055))
                .rotationEffect(.degrees(-6))
                .offset(x: 150, y: -380)
            LaurelWreath(size: 230, color: Color.gold.opacity(0.11))
                .offset(x: -160, y: 320)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: - Card styling

struct CardBackground: ViewModifier {
    var radius: CGFloat = 24
    var shadowOpacity: Double = 0.09
    var shadowRadius: CGFloat = 12
    var shadowY: CGFloat = 6

    func body(content: Content) -> some View {
        content
            .background(
                Color.white,
                in: RoundedRectangle(cornerRadius: radius, style: .continuous)
            )
            .shadow(color: Color.ink.opacity(shadowOpacity), radius: shadowRadius, x: 0, y: shadowY)
    }
}

extension View {
    func card(
        radius: CGFloat = 24,
        shadowOpacity: Double = 0.09,
        shadowRadius: CGFloat = 12,
        shadowY: CGFloat = 6
    ) -> some View {
        modifier(
            CardBackground(radius: radius, shadowOpacity: shadowOpacity, shadowRadius: shadowRadius, shadowY: shadowY))
    }
}

func buttonGradient(colors: [Color]) -> LinearGradient {
    LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
}

// MARK: - Button styles

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = Color.terracotta

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.white)
            .padding(.horizontal, 24)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(
                buttonGradient(colors: [color.opacity(0.94), color]),
                in: RoundedRectangle(cornerRadius: 22, style: .continuous)
            )
            .shadow(color: color.opacity(0.35), radius: 12, x: 0, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.ink)
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(
                Color.white,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .shadow(color: Color.ink.opacity(0.07), radius: 10, x: 0, y: 5)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

// MARK: - Typography helpers (#9)

/// Applies a Dynamic-Type-scaled system font using `@ScaledMetric`.
///
/// The base size keeps the existing visual design, while the scaled size
/// follows the user's text size setting. `maxScale` caps the growth so that
/// compact fixed-height game UI (timer ring, stat pills, wardrobe cards)
/// cannot clip; reading screens (settings, rewards, home) allow the full
/// 2x range.
struct ScaledFontModifier: ViewModifier {
    private let baseSize: CGFloat
    private let weight: Font.Weight
    private let design: Font.Design
    private let maxScale: CGFloat

    @ScaledMetric private var scaledSize: CGFloat

    init(
        size: CGFloat,
        weight: Font.Weight,
        design: Font.Design,
        relativeTo: Font.TextStyle,
        maxScale: CGFloat
    ) {
        self.baseSize = size
        self.weight = weight
        self.design = design
        self.maxScale = maxScale
        _scaledSize = ScaledMetric(wrappedValue: size, relativeTo: relativeTo)
    }

    func body(content: Content) -> some View {
        content.font(
            .system(
                size: min(scaledSize, baseSize * maxScale),
                weight: weight,
                design: design
            )
        )
    }
}

private func defaultTextStyle(for size: CGFloat) -> Font.TextStyle {
    switch size {
    case 32...: .largeTitle
    case 26..<32: .title
    case 20..<26: .title2
    case 17..<20: .headline
    case 14..<17: .body
    case 12..<14: .subheadline
    default: .caption
    }
}

extension View {
    /// Dynamic-Type aware replacement for `.font(.system(size:weight:design:))`.
    ///
    /// - Parameters:
    ///   - size: base point size at the default text size.
    ///   - weight: font weight.
    ///   - design: rounded / serif / default.
    ///   - relativeTo: text style used for scaling; inferred from `size` when nil.
    ///   - maxScale: upper bound relative to the base size (default 2.0 = ~AX2/AX3).
    func scaledFont(
        _ size: CGFloat,
        weight: Font.Weight = .regular,
        design: Font.Design = .default,
        relativeTo: Font.TextStyle? = nil,
        maxScale: CGFloat = 2.0
    ) -> some View {
        modifier(
            ScaledFontModifier(
                size: size,
                weight: weight,
                design: design,
                relativeTo: relativeTo ?? defaultTextStyle(for: size),
                maxScale: maxScale
            )
        )
    }
}

enum Typography {
    struct Token {
        let size: CGFloat
        let weight: Font.Weight
        let design: Font.Design
    }

    static let controlTitle = Token(size: 16, weight: .bold, design: .rounded)
    static let detail = Token(size: 13, weight: .medium, design: .rounded)

    /// A fixed-size font for symbols whose dimensions are part of an illustration.
    static func fixed(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        .system(size: size, weight: weight, design: design)
    }
}

extension View {
    func typography(_ token: Typography.Token) -> some View {
        scaledFont(token.size, weight: token.weight, design: token.design)
    }
}

#Preview("Primary button") {
    Button("Start brushing") {}.buttonStyle(PrimaryButtonStyle()).padding()
}
