import BrushCore
import Foundation
import Observation

/// Thin composition root for the app (#8). State and behaviour live in the
/// focused, observable stores; this type only wires dependencies and exposes
/// the few cross-store operations and launch-option-derived values.
@MainActor
@Observable
final class AppModel {
    let rewards: RewardsStore
    let settings: SettingsStore
    let workshop: WorkshopStore
    let wardrobe: WardrobeStore
    let sessionRecovery: SessionRecoveryStore
    private let persistence: ProgressRepository
    let dateContext: AppDateContext
    let clock: AppClock
    let speech: SpeechAnnouncing
    let audio: AudioPlaying
    let haptics: HapticFeedback
    @ObservationIgnored private let options: LaunchOptions

    /// How long the celebration plays before "Continue" is offered. Debug UI
    /// tests shorten it via `ZP_UI_TEST_FAST`.
    static let celebrationDelay: TimeInterval = 3

    init(
        store: ProgressStore? = nil,
        calendar: Calendar? = nil,
        clock: AppClock? = nil,
        processInfo: ProcessInfo = .processInfo,
        speech: (any SpeechAnnouncing)? = nil,
        audio: (any AudioPlaying)? = nil,
        haptics: (any HapticFeedback)? = nil
    ) {
        let resolvedClock: AppClock = clock ?? SystemClock()
        let resolvedSpeech: any SpeechAnnouncing = speech ?? SpeechCoach()
        let resolvedAudio: any AudioPlaying = audio ?? AudioCoordinator()
        let resolvedHaptics: any HapticFeedback = haptics ?? SystemHaptics()
        let options = LaunchOptions.current(processInfo: processInfo)
        let persistence = ProgressRepository(store: store, clock: resolvedClock, options: options)
        let dateContext = AppDateContext(clock: resolvedClock, calendar: calendar)
        let rewards = RewardsStore(
            repository: persistence, dateContext: dateContext, clock: resolvedClock)
        let settings = SettingsStore(
            repository: persistence, speech: resolvedSpeech, audio: resolvedAudio, clock: resolvedClock)
        let workshop = WorkshopStore(repository: persistence, clock: resolvedClock)
        let wardrobe = WardrobeStore(repository: persistence)
        let sessionRecovery = SessionRecoveryStore(repository: persistence, clock: resolvedClock)

        self.clock = resolvedClock
        self.speech = resolvedSpeech
        self.audio = resolvedAudio
        self.haptics = resolvedHaptics
        self.options = options
        self.persistence = persistence
        self.dateContext = dateContext
        self.rewards = rewards
        self.settings = settings
        self.workshop = workshop
        self.wardrobe = wardrobe
        self.sessionRecovery = sessionRecovery
    }

    /// The schedule for the next session. Debug UI tests can shrink each
    /// zone via `ZP_UI_TEST_ZONE_SECONDS` so a full session finishes fast.
    var schedule: BrushSchedule {
        let mode = settings.mode
        if let seconds = options.zoneSecondsOverride, seconds > 0 {
            return BrushSchedule(mode: mode, zoneDuration: seconds)
        }
        return BrushSchedule(mode: mode)
    }

    var celebrationDelay: TimeInterval {
        options.fastMode ? 0.25 : Self.celebrationDelay
    }

    /// True when debug UI-test fast mode forces Reduce Motion on.
    var forcesReducedMotion: Bool { options.fastMode }

    /// Read-only storage warning for the parent settings card (#13).
    var storageWarning: String? { persistence.storageWarning }

    /// Clears all rewards and restores the default settings.
    func resetProgress() {
        persistence.reset()
        settings.resetServicesAfterProgressReset()
    }
}
