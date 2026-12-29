import XCTest

@testable import ToothBrushHero

@MainActor
final class SpeechLanguageTests: XCTestCase {
    func testPreferredLocalizationMapsToSupportedVoices() {
        XCTAssertEqual(SpeechLanguage.forPreferredLocalization("de"), .german)
        XCTAssertEqual(SpeechLanguage.forPreferredLocalization("de-AT"), .german)
        XCTAssertEqual(SpeechLanguage.forPreferredLocalization("en"), .english)
        XCTAssertEqual(SpeechLanguage.forPreferredLocalization("en-GB"), .english)
        XCTAssertEqual(SpeechLanguage.forPreferredLocalization("zh-Hans"), .chinese)
        XCTAssertEqual(SpeechLanguage.forPreferredLocalization("zh-Hant"), .chinese)
        XCTAssertEqual(SpeechLanguage.forPreferredLocalization("fr"), .english)
    }

    func testVoiceLanguageIdentifiers() {
        XCTAssertEqual(SpeechLanguage.german.rawValue, "de-DE")
        XCTAssertEqual(SpeechLanguage.english.rawValue, "en-US")
        XCTAssertEqual(SpeechLanguage.chinese.rawValue, "zh-CN")
        XCTAssertEqual(SpeechLanguage.chinese.baseCode, "zh")
    }
}
