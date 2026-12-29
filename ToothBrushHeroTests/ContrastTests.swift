import SwiftUI
import UIKit
import XCTest

@testable import ToothBrushHero

/// WCAG AA contrast checks for the design tokens used for text (#9).
///
/// Thresholds: 4.5:1 for normal text, 3:1 for large text / meaningful icons.
@MainActor
final class ContrastTests: XCTestCase {

    private struct RGBA {
        let r: CGFloat
        let g: CGFloat
        let b: CGFloat
        let a: CGFloat
    }

    private func components(_ color: Color) -> RGBA {
        var r: CGFloat = 0
        var g: CGFloat = 0
        var b: CGFloat = 0
        var a: CGFloat = 0
        XCTAssertTrue(UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a))
        return RGBA(r: r, g: g, b: b, a: a)
    }

    /// Composites `foreground` (which may be translucent) over an opaque background.
    private func composite(_ foreground: Color, over background: Color) -> RGBA {
        let fg = components(foreground)
        let bg = components(background)
        return RGBA(
            r: fg.r * fg.a + bg.r * (1 - fg.a),
            g: fg.g * fg.a + bg.g * (1 - fg.a),
            b: fg.b * fg.a + bg.b * (1 - fg.a),
            a: 1
        )
    }

    private func luminance(_ color: RGBA) -> Double {
        func channel(_ value: CGFloat) -> Double {
            let c = Double(value)
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(color.r) + 0.7152 * channel(color.g) + 0.0722 * channel(color.b)
    }

    private func contrast(_ foreground: Color, on background: Color) -> Double {
        let fg = luminance(composite(foreground, over: background))
        let bg = luminance(components(background))
        let lighter = max(fg, bg)
        let darker = min(fg, bg)
        return (lighter + 0.05) / (darker + 0.05)
    }

    private let lightBackgrounds: [(String, Color)] = [
        ("white", Color.white),
        ("marble", Color.marble),
        ("parchment", Color.parchment),
    ]

    func testSecondaryTextTokenMeetsWCAGAAOnAllLightBackgrounds() {
        // Guard against the token accidentally becoming fully opaque (which
        // would make the test vacuous) or too translucent.
        let alpha = components(Color.textSecondary).a
        XCTAssertLessThan(alpha, 0.95)
        XCTAssertGreaterThan(alpha, 0.6)

        for (name, background) in lightBackgrounds {
            let ratio = contrast(Color.textSecondary, on: background)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "textSecondary on \(name): \(ratio)")
        }
    }

    func testTertiaryTextTokenMeetsWCAGAAOnAllLightBackgrounds() {
        for (name, background) in lightBackgrounds {
            let ratio = contrast(Color.textTertiary, on: background)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "textTertiary on \(name): \(ratio)")
        }
    }

    func testAlertTextTokenMeetsWCAGAA() {
        for (name, background) in lightBackgrounds {
            let ratio = contrast(Color.textAlert, on: background)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "textAlert on \(name): \(ratio)")
        }
    }

    func testPrimaryAndDestructiveColorsMeetWCAGAAForText() {
        for (name, foreground) in [
            ("terracotta", Color.terracotta),
            ("terracottaDeep", Color.terracottaDeep),
            ("laurel", Color.laurel),
            ("bronzeDeep", Color.bronzeDeep),
        ] {
            let ratio = contrast(foreground, on: Color.white)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "\(name) on white: \(ratio)")
        }
    }

    func testWhiteTextOnBrandFillsMeetsWCAGAA() {
        for (name, background) in [
            ("terracotta", Color.terracotta),
            ("terracottaDeep", Color.terracottaDeep),
            ("imperialPurple", Color.imperialPurple),
        ] {
            let ratio = contrast(Color.white, on: background)
            XCTAssertGreaterThanOrEqual(ratio, 4.5, "white on \(name): \(ratio)")
        }
    }

    func testDecorativeTerracottaLightMeetsNonTextContrast() {
        let ratio = contrast(Color.terracottaLight, on: Color.white)
        XCTAssertGreaterThanOrEqual(ratio, 3.0, "terracottaLight icon on white: \(ratio)")
    }
}
