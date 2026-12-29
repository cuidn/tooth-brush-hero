import BrushCore
import Foundation
import Observation
import os

/// Owns the persisted `AppProgress` slices and is the single persistence entry
/// point (#8). Stores mutate their slice and call `persist()`; failures are
/// reported through `storageWarning` instead of being dropped silently (#13).
///
/// The settings are stored as separate properties so Observation tracks each
/// setting independently: toggling voice guidance does not invalidate a view
/// that only reads the brushing mode.
@MainActor
@Observable
final class ProgressRepository {
    /// Non-nil when the saved progress could not be read or written (#13).
    private(set) var storageWarning: String?

    var rewards: RewardState
    var mode: BrushMode
    var voiceEnabled: Bool
    var soundEnabled: Bool
    var musicEnabled: Bool
    var rebrushReminder: Bool
    var onboardingCompleted: Bool
    var parentGate: ParentGateGuard
    var workshop: WorkshopState
    var outfit: MiloOutfit
    var activeSession: ActiveSessionRecord?

    @ObservationIgnored private let store: ProgressStore
    @ObservationIgnored private let logger = Logger(
        subsystem: "com.cuidn.toothbrushhero", category: "persistence")
    @ObservationIgnored private var schemaVersion: Int

    init(store: ProgressStore? = nil, clock: AppClock, options: LaunchOptions) {
        let resolvedStore = store ?? UserDefaultsProgressStore()
        self.store = resolvedStore

        // UI tests can start from a clean slate. Debug builds only (#22).
        if options.resetProgress {
            resolvedStore.reset()
        }

        var loaded = AppProgress()
        var loadError: Error?
        do {
            loaded = try resolvedStore.load()
        } catch {
            // #13: never fail silently. The store has already preserved the
            // unreadable payload under a backup key; start fresh and tell the
            // parent about it in the settings screen.
            loaded = AppProgress()
            loadError = error
        }

        var effective = loaded
        // Debug-only screenshot/UI-test hook: unlock the whole wardrobe.
        if options.seedWardrobe {
            effective.rewards.coins = max(effective.rewards.coins, 30)
            effective.rewards.completedSessions = 30
            effective.rewards.currentStreak = 14
            effective.rewards.bestStreak = 14
            effective.rewards.unlockedBadges = Set(BadgeID.allCases)
        }
        if options.skipOnboarding {
            effective.onboardingCompleted = true
        }
        // Discard a stale "session in progress" record on launch (#8). The
        // cleared state is persisted so the offer does not reappear.
        let discardedStaleSession =
            effective.activeSession != nil
            && !(effective.activeSession?.isRestorable(at: clock.now) ?? false)
        if discardedStaleSession {
            effective.activeSession = nil
        }

        self.schemaVersion = effective.schemaVersion
        self.rewards = effective.rewards
        self.mode = effective.settings.mode
        self.voiceEnabled = effective.settings.voiceEnabled
        self.soundEnabled = effective.settings.soundEnabled
        self.musicEnabled = effective.settings.musicEnabled
        self.rebrushReminder = effective.settings.rebrushReminder
        self.onboardingCompleted = effective.onboardingCompleted
        self.parentGate = effective.parentGate
        self.workshop = effective.workshop
        self.outfit = effective.outfit
        self.activeSession = effective.activeSession
        self.storageWarning = loadError == nil ? nil : Strings.loadWarning

        if let loadError {
            logger.error("Loading progress failed: \(String(describing: loadError), privacy: .public)")
        }
        if discardedStaleSession {
            save(effective)
        }
    }

    /// The current settings as the model value used for persistence.
    var settings: AppSettings {
        AppSettings(
            mode: mode,
            voiceEnabled: voiceEnabled,
            soundEnabled: soundEnabled,
            musicEnabled: musicEnabled,
            rebrushReminder: rebrushReminder
        )
    }

    /// Saves the current progress and reports failures instead of dropping
    /// them silently (#13).
    func persist() {
        save(snapshot())
    }

    /// Clears the stored progress and resets every slice to defaults.
    func reset() {
        store.reset()
        let defaults = AppProgress()
        rewards = defaults.rewards
        mode = defaults.settings.mode
        voiceEnabled = defaults.settings.voiceEnabled
        soundEnabled = defaults.settings.soundEnabled
        musicEnabled = defaults.settings.musicEnabled
        rebrushReminder = defaults.settings.rebrushReminder
        onboardingCompleted = defaults.onboardingCompleted
        parentGate = defaults.parentGate
        workshop = defaults.workshop
        outfit = defaults.outfit
        activeSession = defaults.activeSession
        schemaVersion = AppProgress.currentSchemaVersion
        storageWarning = nil
    }

    private func snapshot() -> AppProgress {
        AppProgress(
            schemaVersion: schemaVersion,
            rewards: rewards,
            settings: settings,
            workshop: workshop,
            outfit: outfit,
            parentGate: parentGate,
            activeSession: activeSession,
            onboardingCompleted: onboardingCompleted
        )
    }

    private func save(_ progress: AppProgress) {
        do {
            try store.save(progress)
        } catch {
            logger.error("Saving progress failed: \(String(describing: error), privacy: .public)")
            if storageWarning == nil {
                storageWarning = Strings.saveWarning
            }
        }
    }
}
