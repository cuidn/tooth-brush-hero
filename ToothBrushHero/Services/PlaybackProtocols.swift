import BrushCore
import Foundation

/// Abstraction over the German voice coach (#17) so orchestration can be
/// unit-tested with a fake.
@MainActor
protocol SpeechAnnouncing: AnyObject, Sendable {
    var enabled: Bool { get set }
    /// Whether a German TTS voice is available on this device (#15).
    /// `nonisolated`: the lookup can block, so callers run it off the main actor.
    nonisolated var voiceAvailable: Bool { get }
    /// Called on the main thread when speech starts/ends (used to duck music).
    var onSpeechActivityChanged: ((Bool) -> Void)? { get set }

    func speak(_ text: String)
    func stop()
    func announceStart(firstZone: ZoneID, surface: BrushSurface)
    func announceZone(_ zone: ZoneID, surface: BrushSurface, gateNumber: Int, conqueredGate: Int?, isLast: Bool)
    func announceResume(_ zone: ZoneID, surface: BrushSurface)
    /// The next surface (inside, chewing surfaces) inside the same area (#6).
    func announceSurface(_ surface: BrushSurface, zone: ZoneID)
    func announceFinish()
}

/// Abstraction over effects, the looping march and the audio session (#15,
/// #17) so AppModel/SessionOrchestrator can run against a fake in tests.
@MainActor
protocol AudioPlaying: AnyObject {
    /// Short effects (horn, triumph, coin) on/off.
    var enabled: Bool { get set }
    /// March during brushing on/off.
    var musicEnabled: Bool { get set }

    func activateSession()
    func deactivateSession()
    func zoneHorn()
    func triumph()
    func coin()
    func startMarch()
    func pauseMarch()
    func resumeMarch()
    func stopMarch()
    func duckMusic(_ ducked: Bool)
    func setMusicEnabled(_ enabled: Bool)
}

extension SpeechAnnouncing {
    /// Fakes and non-system implementations are assumed to have a voice.
    nonisolated var voiceAvailable: Bool { true }
}
