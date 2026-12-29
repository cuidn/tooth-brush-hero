import Foundation

/// The languages the voice coach can speak, mapped from the app localization.
enum SpeechLanguage: String, CaseIterable {
    case german = "de-DE"
    case english = "en-US"
    case chinese = "zh-CN"

    var baseCode: String { String(rawValue.prefix(2)) }

    /// Maps an app localization identifier (e.g. "de", "en", "zh-Hans") to a
    /// supported TTS language; unknown languages fall back to English.
    static func forPreferredLocalization(_ identifier: String) -> SpeechLanguage {
        if identifier.hasPrefix("de") { return .german }
        if identifier.hasPrefix("zh") { return .chinese }
        return .english
    }

    static var current: SpeechLanguage {
        let preferred =
            Bundle.main.preferredLocalizations.first
            ?? Locale.preferredLanguages.first
            ?? "en"
        return forPreferredLocalization(preferred)
    }
}
