import AVFoundation
import BrushCore
import Foundation

/// Voice guidance using the system TTS voice in the app's current language.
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

final class SpeechCoach: NSObject, AVSpeechSynthesizerDelegate, SpeechAnnouncing {
    var enabled = true

    /// Called on the main thread when speech starts or ends, so the music
    /// can duck under the announcements.
    var onSpeechActivityChanged: ((Bool) -> Void)?

    /// Whether a TTS voice for the current app language is installed (#15).
    var voiceAvailable: Bool { Self.preferredVoice(for: .current) != nil }

    private let synthesizer = AVSpeechSynthesizer()

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    /// Picks the best installed voice for `language`: enhanced/premium quality
    /// first, then an exact region match, then any voice of the language, and
    /// finally the system voice for the exact locale. Returns `nil` when no
    /// voice for that language is available at all.
    static func preferredVoice(for language: SpeechLanguage) -> AVSpeechSynthesisVoice? {
        let languageCode = language.rawValue
        let candidates = AVSpeechSynthesisVoice.speechVoices().filter {
            $0.language.hasPrefix(language.baseCode)
        }
        if let best = candidates.max(by: {
            Self.score($0, preferredCode: languageCode) < Self.score($1, preferredCode: languageCode)
        }) {
            return best
        }
        return AVSpeechSynthesisVoice(language: languageCode)
    }

    private static func score(_ voice: AVSpeechSynthesisVoice, preferredCode: String) -> Int {
        let quality: Int
        switch voice.quality {
        case .premium:
            quality = 3
        case .enhanced:
            quality = 2
        default:
            quality = 1
        }
        return quality * 2 + (voice.language == preferredCode ? 1 : 0)
    }

    /// Speaks `text` in the current app language. A new announcement
    /// interrupts the previous one so instructions never overlap.
    func speak(_ text: String) {
        guard enabled else { return }
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = Self.preferredVoice(for: .current)
        utterance.rate = 0.48
        utterance.pitchMultiplier = 1.12
        utterance.preUtteranceDelay = 0.05
        synthesizer.speak(utterance)
    }

    func stop() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    // MARK: - Session announcements

    func announceStart(firstZone: ZoneID) {
        speak(Strings.speechStart(zone: firstZone.spokenName))
    }

    /// Announces the newly reached gate.
    ///
    /// - Parameters:
    ///   - zone: the area of the new gate.
    ///   - gateNumber: one-based number of the new gate.
    ///   - conqueredGate: number of the gate that was just liberated, if any.
    ///   - isLast: whether `zone` is the last gate of the session.
    func announceZone(_ zone: ZoneID, gateNumber: Int, conqueredGate: Int?, isLast: Bool) {
        speak(
            Strings.speechZone(
                zone: zone.spokenName,
                gateNumber: gateNumber,
                conqueredGate: conqueredGate,
                isLast: isLast
            )
        )
    }

    func announceResume(_ zone: ZoneID) {
        speak(Strings.speechResume(zone: zone.spokenName))
    }

    func announceFinish() {
        speak(Strings.speechFinish)
    }

    // MARK: - AVSpeechSynthesizerDelegate

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        notifySpeechActivity(true)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        notifySpeechActivity(false)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        notifySpeechActivity(false)
    }

    private func notifySpeechActivity(_ speaking: Bool) {
        DispatchQueue.main.async { [weak self] in
            self?.onSpeechActivityChanged?(speaking)
        }
    }
}
