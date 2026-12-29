import Foundation

/// Pure state machine for audio interruptions (#15): "interruption began ->
/// pause the march; interruption ended with shouldResume -> reactivate and
/// resume, but only if the march was really playing and still enabled".
///
/// Kept separate from `AudioCoordinator` (which wraps AVFoundation) so it is
/// fully unit-testable and counted by the app logic coverage floor (#17).
enum AudioInterruptionAction: Equatable {
    case pauseMusic
    case activateSessionAndResumeMusic
}

struct AudioInterruptionPolicy: Equatable {
    private(set) var wasPlaying = false

    mutating func began(musicIsPlaying: Bool) -> AudioInterruptionAction? {
        wasPlaying = musicIsPlaying
        return musicIsPlaying ? .pauseMusic : nil
    }

    mutating func ended(shouldResume: Bool, musicEnabled: Bool) -> AudioInterruptionAction? {
        defer { wasPlaying = false }
        guard shouldResume, musicEnabled, wasPlaying else { return nil }
        return .activateSessionAndResumeMusic
    }
}
