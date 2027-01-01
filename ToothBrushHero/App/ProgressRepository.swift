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

    private(set) var rewards: RewardState
    private(set) var mode: BrushMode
    private(set) var voiceEnabled: Bool
    private(set) var soundEnabled: Bool
    private(set) var musicEnabled: Bool
    private(set) var rebrushReminder: Bool
    private(set) var puzzleGridSize: Int
    private(set) var onboardingCompleted: Bool
    private(set) var parentGate: ParentGateGuard
    private(set) var workshop: WorkshopState
    private(set) var outfit: MiloOutfit
    private(set) var activeSession: ActiveSessionRecord?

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
        // Debug-only UI-test hook: seed a 4x4 puzzle with only the last tile
        // left in the tray (#47).
        if options.seedPuzzleLast {
            var puzzle = PuzzleState(gridSize: 4)
            for piece in 0..<(puzzle.pieceCount - 1) {
                puzzle.place(piece: piece, atSlot: piece)
            }
            effective.workshop.puzzle = puzzle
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
        self.puzzleGridSize = effective.settings.puzzleGridSize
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

    /// Controlled mutations for the focused stores. The slices stay
    /// read-only to callers so a view cannot assign persisted state and bypass
    /// store rules such as unlock checks (#8).
    @discardableResult
    func updateRewards<R>(_ body: (inout RewardState) -> R) -> R {
        body(&rewards)
    }

    @discardableResult
    func updateWorkshop<R>(_ body: (inout WorkshopState) -> R) -> R {
        body(&workshop)
    }

    @discardableResult
    func updateOutfit<R>(_ body: (inout MiloOutfit) -> R) -> R {
        body(&outfit)
    }

    @discardableResult
    func updateParentGate<R>(_ body: (inout ParentGateGuard) -> R) -> R {
        body(&parentGate)
    }

    func setActiveSession(_ record: ActiveSessionRecord?) {
        activeSession = record
    }

    func setMode(_ mode: BrushMode) { self.mode = mode }
    func setVoiceEnabled(_ enabled: Bool) { voiceEnabled = enabled }
    func setSoundEnabled(_ enabled: Bool) { soundEnabled = enabled }
    func setMusicEnabled(_ enabled: Bool) { musicEnabled = enabled }
    func setRebrushReminder(_ enabled: Bool) { rebrushReminder = enabled }
    func setPuzzleGridSize(_ size: Int) {
        guard PuzzleState.allowedGridSizes.contains(size) else { return }
        puzzleGridSize = size
    }
    func setOnboardingCompleted(_ completed: Bool) { onboardingCompleted = completed }

    /// The current settings as the model value used for persistence.
    var settings: AppSettings {
        AppSettings(
            mode: mode,
            voiceEnabled: voiceEnabled,
            soundEnabled: soundEnabled,
            musicEnabled: musicEnabled,
            rebrushReminder: rebrushReminder,
            puzzleGridSize: puzzleGridSize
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
        puzzleGridSize = defaults.settings.puzzleGridSize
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
