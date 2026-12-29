import BrushCore
import Combine
import Foundation
import SwiftUI
import UIKit
import os

/// Global app state: persisted progress, settings, reward bookkeeping and
/// the audio services used by the views.
///
/// All side-effecting services and the clock are injected (#17) so the
/// model can be unit tested with fakes. Session timing uses the monotonic
/// `clock.uptime`; calendar days use `clock.now` with a calendar that is
/// refreshed on day/time-zone changes (#14).
@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var progress: AppProgress
    /// Non-nil when the saved progress could not be read or written (#13).
    /// The parent area shows this as a warning card instead of failing silently.
    @Published private(set) var storageWarning: String?
    /// Incremented whenever the calendar day, time zone or system clock may
    /// have changed, so SwiftUI re-evaluates date-derived state at midnight
    /// even without a user interaction (#14).
    @Published private(set) var dayRevision: Int = 0

    /// Calendar used to map instants to local days. Refreshed from
    /// `Calendar.current` when the time zone changes unless it was injected
    /// explicitly (tests keep their pinned calendar).
    private(set) var calendar: Calendar

    /// Injectable services (#17).
    let clock: AppClock
    let speech: SpeechAnnouncing
    let audio: AudioPlaying
    let haptics: HapticFeedback

    private let store: ProgressStore
    private let options: LaunchOptions
    private let calendarIsPinned: Bool
    private let logger = Logger(subsystem: "com.cuidn.toothbrushhero", category: "persistence")
    private var timeCancellables: Set<AnyCancellable> = []

    init(
        store: ProgressStore? = nil,
        calendar: Calendar? = nil,
        clock: AppClock? = nil,
        processInfo: ProcessInfo = .processInfo,
        speech: (any SpeechAnnouncing)? = nil,
        audio: (any AudioPlaying)? = nil,
        haptics: (any HapticFeedback)? = nil
    ) {
        self.calendar = calendar ?? .current
        self.calendarIsPinned = calendar != nil
        let resolvedClock: AppClock = clock ?? SystemClock()
        self.clock = resolvedClock
        let resolvedSpeech: any SpeechAnnouncing = speech ?? SpeechCoach()
        self.speech = resolvedSpeech
        let resolvedAudio: any AudioPlaying = audio ?? AudioCoordinator()
        self.audio = resolvedAudio
        let resolvedHaptics: any HapticFeedback = haptics ?? SystemHaptics()
        self.haptics = resolvedHaptics

        let resolvedStore = store ?? UserDefaultsProgressStore()
        self.store = resolvedStore
        let options = LaunchOptions.current(processInfo: processInfo)
        self.options = options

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
            // unreadable payload under a backup key; start fresh and tell
            // the parent about it in the settings screen.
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
            && !(effective.activeSession?.isRestorable(at: resolvedClock.now) ?? false)
        if discardedStaleSession {
            effective.activeSession = nil
        }
        self.progress = effective
        self.storageWarning = loadError == nil ? nil : Strings.loadWarning
        resolvedSpeech.enabled = effective.settings.voiceEnabled
        resolvedAudio.enabled = effective.settings.soundEnabled
        resolvedAudio.setMusicEnabled(effective.settings.musicEnabled)
        // Duck the march while the voice coach is speaking. `SpeechCoach`
        // already calls back on the main thread, so this is a single hop.
        resolvedSpeech.onSpeechActivityChanged = { [weak resolvedAudio] speaking in
            resolvedAudio?.duckMusic(speaking)
        }
        observeTimeChanges()
        if let loadError {
            logger.error("Loading progress failed: \(String(describing: loadError), privacy: .public)")
        }
        if discardedStaleSession {
            persist()
        }
    }

    /// Saves the current progress and reports failures instead of dropping
    /// them silently (#13).
    private func persist() {
        do {
            try store.save(progress)
        } catch {
            logger.error("Saving progress failed: \(String(describing: error), privacy: .public)")
            if storageWarning == nil {
                storageWarning = Strings.saveWarning
            }
        }
    }

    // MARK: - Day / time-zone changes (#14)

    private func observeTimeChanges() {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            .NSCalendarDayChanged,
            .NSSystemTimeZoneDidChange,
            UIApplication.significantTimeChangeNotification,
        ]
        for name in names {
            center.publisher(for: name)
                .sink { [weak self] _ in
                    Task { @MainActor in
                        self?.refreshTimeContext()
                    }
                }
                .store(in: &timeCancellables)
        }
    }

    /// Re-reads the system calendar and invalidates derived day state.
    /// Called by the notifications above and directly in unit tests.
    func refreshTimeContext() {
        if !calendarIsPinned {
            calendar = Calendar.current
        }
        dayRevision &+= 1
    }

    // MARK: - Derived state

    var coins: Int { progress.rewards.coins }

    var activeStreak: Int {
        RewardEngine.activeStreak(of: progress.rewards, at: clock.now, calendar: calendar)
    }

    var bestStreak: Int { progress.rewards.bestStreak }

    var todaySessions: Int {
        RewardEngine.sessions(on: clock.now, state: progress.rewards, calendar: calendar)
    }

    /// Whether today's morning slot already has a rewarded session (#3).
    var morningDoneToday: Bool {
        RewardEngine.isSlotDone(
            .morning,
            on: DayKey(date: clock.now, calendar: calendar),
            state: progress.rewards
        )
    }

    /// Whether today's evening slot already has a rewarded session (#3).
    var eveningDoneToday: Bool {
        RewardEngine.isSlotDone(
            .evening,
            on: DayKey(date: clock.now, calendar: calendar),
            state: progress.rewards
        )
    }

    var settings: AppSettings { progress.settings }

    /// Whether the system has a TTS voice for the current app language (#15).
    /// The parent settings show a hint when this is false. Optimistic (`true`)
    /// until `refreshVoiceAvailability()` has finished, so the hint never
    /// appears spuriously and the UI never waits for the lookup.
    @Published private(set) var isVoiceAvailable = true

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

    /// Unlocked trophies in badge order (used by the mosaic workshop tray).
    var unlockedBadgeList: [BadgeID] {
        BadgeID.allCases.filter { progress.rewards.unlockedBadges.contains($0) }
    }

    /// The child's free-play mosaic.
    var workshop: WorkshopState { progress.workshop }

    /// Milo's active outfit: the saved selection with locked items replaced
    /// by safe defaults.
    var outfit: MiloOutfit {
        progress.outfit.sanitized(for: progress.rewards)
    }

    /// The schedule for the next session. Debug UI tests can shrink each
    /// zone via `ZP_UI_TEST_ZONE_SECONDS` so a full session finishes fast.
    var schedule: BrushSchedule {
        let mode = progress.settings.mode
        if let seconds = options.zoneSecondsOverride, seconds > 0 {
            return BrushSchedule(mode: mode, zoneDuration: seconds)
        }
        return BrushSchedule(mode: mode)
    }

    /// How long the celebration plays before "Continue" is offered. Debug UI
    /// tests shorten it via `ZP_UI_TEST_FAST`.
    static let celebrationDelay: TimeInterval = 3

    var celebrationDelay: TimeInterval {
        options.fastMode ? 0.25 : Self.celebrationDelay
    }

    /// True when debug UI-test fast mode forces Reduce Motion on.
    var forcesReducedMotion: Bool { options.fastMode }

    // MARK: - Actions

    /// Records a newly finished session at `date` (the wall-clock finish
    /// time, chosen by the caller from the injected clock) and returns what
    /// the child earned. A saved in-progress session is consumed so a
    /// restored session can never be resumed and awarded twice (#8).
    func completeSession(at date: Date) -> CompletionReward {
        let reward = RewardEngine.recordCompletion(
            state: &progress.rewards,
            at: date,
            calendar: calendar
        )
        progress.activeSession = nil
        persist()
        return reward
    }

    /// Convenience: attributes the session to the current wall-clock day.
    func completeSession() -> CompletionReward {
        completeSession(at: clock.now)
    }

    func setMode(_ mode: BrushMode) {
        guard progress.settings.mode != mode else { return }
        progress.settings.mode = mode
        // A pending session for the old duration must not be offered after
        // the parent changed the mode (#8).
        progress.activeSession = nil
        persist()
    }

    // MARK: - Session in progress (#8)

    /// The persisted session that may be offered as "Weiterputzen?" now, or
    /// `nil` when there is none or it has expired (2 h window).
    var restorableSession: ActiveSessionRecord? {
        guard let record = progress.activeSession, record.isRestorable(at: clock.now) else {
            return nil
        }
        return record
    }

    /// Saves a lightweight session-in-progress record (paused or running).
    func setActiveSession(_ record: ActiveSessionRecord) {
        progress.activeSession = record
        persist()
    }

    /// Clears the saved session (quit, fresh start or consumed on completion).
    func clearActiveSession() {
        guard progress.activeSession != nil else { return }
        progress.activeSession = nil
        persist()
    }

    func setVoiceEnabled(_ enabled: Bool) {
        guard progress.settings.voiceEnabled != enabled else { return }
        progress.settings.voiceEnabled = enabled
        speech.enabled = enabled
        if !enabled { speech.stop() }
        persist()
    }

    func setSoundEnabled(_ enabled: Bool) {
        guard progress.settings.soundEnabled != enabled else { return }
        progress.settings.soundEnabled = enabled
        audio.enabled = enabled
        persist()
    }

    /// Roman march during brushing on/off (v1.5).
    func setMusicEnabled(_ enabled: Bool) {
        guard progress.settings.musicEnabled != enabled else { return }
        progress.settings.musicEnabled = enabled
        audio.setMusicEnabled(enabled)
        persist()
    }

    /// Re-brush reminder for parents on the celebration screen (#6).
    func setRebrushReminder(_ enabled: Bool) {
        guard progress.settings.rebrushReminder != enabled else { return }
        progress.settings.rebrushReminder = enabled
        persist()
    }

    // MARK: - Onboarding (#6)

    /// The first-run intro was finished or skipped.
    func completeOnboarding() {
        guard !progress.onboardingCompleted else { return }
        progress.onboardingCompleted = true
        persist()
    }

    /// Shows the intro again (parent settings).
    func replayOnboarding() {
        guard progress.onboardingCompleted else { return }
        progress.onboardingCompleted = false
        persist()
    }

    // MARK: - Parent gate (#21)

    /// Seconds until the current parent-gate lockout expires (0 = open).
    func parentGateRemainingLockout() -> TimeInterval {
        progress.parentGate.remainingLockout(at: clock.now)
    }

    /// Counts a wrong parent-gate answer, persists the new guard state and
    /// returns the lockout duration that applies (0 = retry immediately).
    @discardableResult
    func registerParentGateFailure() -> TimeInterval {
        let lock = progress.parentGate.registerFailure(at: clock.now)
        persist()
        return lock
    }

    /// Clears the failure counter and any lockout after a correct answer.
    func registerParentGateSuccess() {
        progress.parentGate.registerSuccess()
        persist()
    }

    // MARK: - Mosaik-Werkstatt (v1.3)

    /// Adds a sticker for an unlocked trophy and persists the new mosaic.
    @discardableResult
    func placeSticker(_ badge: BadgeID, atX x: Double, y: Double) -> MosaicPlacement? {
        guard
            let placement = progress.workshop.place(
                badge: badge,
                x: x,
                y: y,
                unlockedBadges: progress.rewards.unlockedBadges
            )
        else {
            return nil
        }
        persist()
        return placement
    }

    func moveSticker(_ id: UUID, toX x: Double, y: Double) {
        progress.workshop.move(id: id, x: x, y: y)
        persist()
    }

    func removeSticker(_ id: UUID) {
        progress.workshop.remove(id: id)
        persist()
    }

    func clearWorkshop() {
        progress.workshop.removeAll()
        persist()
    }

    // MARK: - Milos Garderobe (v1.4)

    /// Selects a headgear item. Returns `false` (and changes nothing) when
    /// the item has not been unlocked yet.
    @discardableResult
    func selectHeadgear(_ gear: Headgear) -> Bool {
        guard gear.isUnlocked(by: progress.rewards) else { return false }
        guard progress.outfit.head != gear else { return true }
        progress.outfit.head = gear
        persist()
        return true
    }

    @discardableResult
    func selectBackgear(_ gear: Backgear) -> Bool {
        guard gear.isUnlocked(by: progress.rewards) else { return false }
        guard progress.outfit.back != gear else { return true }
        progress.outfit.back = gear
        persist()
        return true
    }

    @discardableResult
    func selectExtragear(_ gear: ExtraGear) -> Bool {
        guard gear.isUnlocked(by: progress.rewards) else { return false }
        guard progress.outfit.extra != gear else { return true }
        progress.outfit.extra = gear
        persist()
        return true
    }

    /// Clears all rewards and restores the default settings.
    func resetProgress() {
        store.reset()
        progress = AppProgress()
        storageWarning = nil
        speech.enabled = progress.settings.voiceEnabled
        audio.enabled = progress.settings.soundEnabled
        audio.setMusicEnabled(progress.settings.musicEnabled)
        audio.stopMarch()
        speech.stop()
    }

    /// Called when a session screen opens so TTS and effects can play even
    /// when the ring/silent switch is on. Safe to call repeatedly.
    func prepareAudio() {
        audio.activateSession()
    }
}
