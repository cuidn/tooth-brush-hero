import BrushCore
import Foundation
import Observation

/// Parent settings, onboarding flag, parent-gate guard and voice availability
/// (#8). Each setting is observed independently through the repository so a
/// voice toggle does not invalidate views that only read the brushing mode.
@MainActor
@Observable
final class SettingsStore {
    @ObservationIgnored private let repository: ProgressRepository
    @ObservationIgnored private let speech: SpeechAnnouncing
    @ObservationIgnored private let audio: AudioPlaying
    @ObservationIgnored private let clock: AppClock

    /// Whether the system has a TTS voice for the current app language (#15).
    /// Optimistic (`true`) until `refreshVoiceAvailability()` has finished, so
    /// the hint never appears spuriously and the UI never waits for the lookup.
    private(set) var isVoiceAvailable = true

    init(
        repository: ProgressRepository,
        speech: SpeechAnnouncing,
        audio: AudioPlaying,
        clock: AppClock
    ) {
        self.repository = repository
        self.speech = speech
        self.audio = audio
        self.clock = clock

        speech.enabled = repository.voiceEnabled
        audio.enabled = repository.soundEnabled
        audio.setMusicEnabled(repository.musicEnabled)
        // Duck the march while the voice coach is speaking. `SpeechCoach`
        // already calls back on the main thread, so this is a single hop.
        speech.onSpeechActivityChanged = { [weak audio] speaking in
            audio?.duckMusic(speaking)
        }
    }

    var mode: BrushMode { repository.mode }
    var voiceEnabled: Bool { repository.voiceEnabled }
    var soundEnabled: Bool { repository.soundEnabled }
    var musicEnabled: Bool { repository.musicEnabled }
    var rebrushReminder: Bool { repository.rebrushReminder }
    var puzzleGridSize: Int { repository.puzzleGridSize }
    var onboardingCompleted: Bool { repository.onboardingCompleted }

    /// Looks the voice up **off the main thread**: the first
    /// `AVSpeechSynthesisVoice.speechVoices()` call can block for seconds
    /// (measured 38 s on a cold iOS Simulator) and used to freeze the parent
    /// settings screen when it was evaluated during view updates.
    func refreshVoiceAvailability() async {
        let speech = speech
        let available = await Task.detached(priority: .utility) { speech.voiceAvailable }.value
        if available != isVoiceAvailable {
            isVoiceAvailable = available
        }
    }

    func setMode(_ mode: BrushMode) {
        guard repository.mode != mode else { return }
        repository.setMode(mode)
        // A pending session for the old duration must not be offered after
        // the parent changed the mode (#8).
        repository.setActiveSession(nil)
        repository.persist()
    }

    func setVoiceEnabled(_ enabled: Bool) {
        guard repository.voiceEnabled != enabled else { return }
        repository.setVoiceEnabled(enabled)
        speech.enabled = enabled
        if !enabled { speech.stop() }
        repository.persist()
    }

    func setSoundEnabled(_ enabled: Bool) {
        guard repository.soundEnabled != enabled else { return }
        repository.setSoundEnabled(enabled)
        audio.enabled = enabled
        repository.persist()
    }

    /// Roman march during brushing on/off (v1.5).
    func setMusicEnabled(_ enabled: Bool) {
        guard repository.musicEnabled != enabled else { return }
        repository.setMusicEnabled(enabled)
        audio.setMusicEnabled(enabled)
        repository.persist()
    }

    /// Re-brush reminder for parents on the celebration screen (#6).
    func setRebrushReminder(_ enabled: Bool) {
        guard repository.rebrushReminder != enabled else { return }
        repository.setRebrushReminder(enabled)
        repository.persist()
    }

    /// Grid size for newly started Arena mosaic puzzles (#45).
    func setPuzzleGridSize(_ size: Int) {
        guard PuzzleState.allowedGridSizes.contains(size),
            repository.puzzleGridSize != size
        else { return }
        repository.setPuzzleGridSize(size)
        repository.persist()
    }

    // MARK: - Onboarding (#6)

    /// The first-run intro was finished or skipped.
    func completeOnboarding() {
        guard !repository.onboardingCompleted else { return }
        repository.setOnboardingCompleted(true)
        repository.persist()
    }

    /// Shows the intro again (parent settings).
    func replayOnboarding() {
        guard repository.onboardingCompleted else { return }
        repository.setOnboardingCompleted(false)
        repository.persist()
    }

    // MARK: - Parent gate (#21)

    /// Seconds until the current parent-gate lockout expires (0 = open).
    func parentGateRemainingLockout() -> TimeInterval {
        repository.parentGate.remainingLockout(at: clock.now)
    }

    /// Counts a wrong parent-gate answer, persists the new guard state and
    /// returns the lockout duration that applies (0 = retry immediately).
    @discardableResult
    func registerParentGateFailure() -> TimeInterval {
        let lock = repository.updateParentGate { guardState in
            guardState.registerFailure(at: clock.now)
        }
        repository.persist()
        return lock
    }

    /// Clears the failure counter and any lockout after a correct answer.
    func registerParentGateSuccess() {
        repository.updateParentGate { guardState in
            guardState.registerSuccess()
        }
        repository.persist()
    }

    // MARK: - Service synchronization

    /// Applies the current persisted settings to the audio services and stops
    /// any playback left running from before a progress reset.
    func resetServicesAfterProgressReset() {
        speech.enabled = repository.voiceEnabled
        audio.enabled = repository.soundEnabled
        audio.setMusicEnabled(repository.musicEnabled)
        audio.stopMarch()
        speech.stop()
    }
}
