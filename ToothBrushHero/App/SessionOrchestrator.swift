import BrushCore
import Foundation
import UIKit

/// Transient story banner shown at the top of the session screen.
struct BannerMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let icon: String
}

/// Drives a `BrushSession` and all session side effects (#14, #17).
///
/// Extracted from `SessionView` so the timing, announcement, audio and
/// active-session persistence can be unit tested with a fake clock, speech,
/// audio, haptics and announcement sink. Time comes exclusively from the
/// injected `AppClock`: `uptime` (monotonic) for the timer, `now` (wall
/// clock) only for the calendar day at completion and the restore expiry.
///
/// Published snapshots only change when something visible changes (the
/// displayed second, the zone or the state), so the view tree is not
/// re-evaluated 20 times per second (#11). The progress ring reads the live
/// session through `progressNow()` from its own `TimelineView`.
@MainActor
final class SessionOrchestrator: ObservableObject {
    @Published private(set) var snapshot: SessionSnapshot
    @Published private(set) var reward: CompletionReward?
    @Published private(set) var banner: BannerMessage?

    let schedule: BrushSchedule

    /// Called when the user confirms quitting the session so the view can
    /// dismiss itself.
    var onDismiss: (() -> Void)?

    private let clock: AppClock
    private let speech: SpeechAnnouncing
    private let audio: AudioPlaying
    private let haptics: HapticFeedback
    private let completeSession: (Date) -> CompletionReward
    private let onActiveSessionChanged: ((ActiveSessionRecord?) -> Void)?
    private let announceForAccessibility: (String) -> Void

    private var session: BrushSession
    private var didStart = false
    private var didFinish = false
    /// A restored session waits on its paused overlay until the child taps
    /// "Weiterputzen"; audio/speech start only then (#8).
    private var pendingRestore = false
    private var bannerTask: Task<Void, Never>?
    private var coinTask: Task<Void, Never>?
    private var lastPersistedElapsed: TimeInterval = 0
    /// Persist an in-progress session at most every 5 completely brushed
    /// seconds while running; pause/background/zone changes save immediately.
    private let periodicSaveInterval: TimeInterval = 5

    init(
        schedule: BrushSchedule,
        restoring: ActiveSessionRecord? = nil,
        clock: AppClock,
        speech: SpeechAnnouncing,
        audio: AudioPlaying,
        haptics: HapticFeedback,
        onActiveSessionChanged: ((ActiveSessionRecord?) -> Void)? = nil,
        announceForAccessibility: @escaping (String) -> Void = SessionOrchestrator.systemAnnouncement,
        completeSession: @escaping (Date) -> CompletionReward
    ) {
        self.clock = clock
        self.speech = speech
        self.audio = audio
        self.haptics = haptics
        self.completeSession = completeSession
        self.onActiveSessionChanged = onActiveSessionChanged
        self.announceForAccessibility = announceForAccessibility

        let start = clock.uptime
        if let restoring, let restored = restoring.makeSession(now: start) {
            self.schedule = restoring.schedule
            self.session = restored
            self.snapshot = restored.snapshot(at: start)
            self.pendingRestore = true
        } else {
            let fresh = BrushSession(schedule: schedule, now: start)
            self.schedule = schedule
            self.session = fresh
            self.snapshot = fresh.snapshot(at: start)
        }
    }

    // MARK: - Accessibility announcements (#9)

    /// Default announcement sink: only speaks when VoiceOver is running.
    /// Hops to the main actor so UIKit is always called on the main thread
    /// (the default argument itself is nonisolated).
    nonisolated static func systemAnnouncement(_ message: String) {
        Task { @MainActor in
            guard UIAccessibility.isVoiceOverRunning else { return }
            UIAccessibility.post(notification: .announcement, argument: message)
        }
    }

    private func announce(_ message: String) {
        announceForAccessibility(message)
    }

    // MARK: - Live values (no publishing)

    /// Smooth progress for the ring, read from its own `TimelineView` so the
    /// rest of the screen is not re-evaluated 30 times a second (#11).
    func progressNow() -> Double {
        session.snapshot(at: clock.uptime).progress
    }

    /// Brushing time completed right now (used for the quit summary).
    var liveElapsed: TimeInterval {
        session.elapsed(at: clock.uptime)
    }

    // MARK: - Lifecycle

    /// Activates the audio session, starts the march and announces the
    /// first zone. A restored session stays paused until `resume()` (#8).
    func start() {
        guard !didStart else { return }
        didStart = true
        if pendingRestore {
            return
        }
        audio.activateSession()
        audio.startMarch()
        speech.announceStart(firstZone: snapshot.zone.id, surface: snapshot.surface)
        showBanner(BannerMessage(text: Strings.defendFirstGate, icon: "shield.fill"))
        haptics.button()
        announce(
            Strings.voiceOverWithSurface(
                Strings.voiceOverStart(zone: snapshot.zone.id.displayName, gateCount: schedule.count),
                zone: snapshot.zone.id.displayName, surface: snapshot.surface
            ))
    }

    /// Advances the session to the current monotonic time (~5 Hz).
    func tick() {
        guard !didFinish, snapshot.state != .finished else { return }
        let now = clock.uptime
        session.finishIfDue(at: now)
        update(at: now)
        savePeriodically()
    }

    /// Manual pause (pause button).
    func pause() {
        guard snapshot.state == .running else { return }
        session.pause(now: clock.uptime)
        update(at: clock.uptime)
        persistActiveSession()
        announce(Strings.voiceOverPause)
    }

    /// Resumes a paused session (resume button, also for a restored session).
    func resume() {
        guard snapshot.state == .paused else { return }
        pendingRestore = false
        session.resume(now: clock.uptime)
        update(at: clock.uptime)
        persistActiveSession()
        announce(
            Strings.voiceOverWithSurface(
                Strings.voiceOverResume(zone: snapshot.zone.id.displayName), zone: snapshot.zone.id.displayName,
                surface: snapshot.surface
            ))
    }

    /// The app left the foreground: pause the session, save the in-progress
    /// record and release the audio session so other apps' audio is no
    /// longer ducked (#1, #8, #15).
    func applicationDidEnterBackground() {
        if snapshot.state == .running {
            pause()
        } else {
            persistActiveSession()
        }
        speech.stop()
        audio.deactivateSession()
    }

    /// Stops the march, stops speech and releases the audio session. Called
    /// when the screen disappears; idempotent. It deliberately does **not**
    /// clear the saved session (#8): the record must survive a suspension.
    func stop() {
        bannerTask?.cancel()
        coinTask?.cancel()
        bannerTask = nil
        coinTask = nil
        speech.stop()
        audio.stopMarch()
        audio.deactivateSession()
    }

    /// Quits the session (after the confirmation dialog): clears the saved
    /// session and dismisses the screen.
    func quit() {
        onActiveSessionChanged?(nil)
        stop()
        onDismiss?()
    }

    // MARK: - State transitions

    private func update(at now: TimeInterval) {
        let previous = snapshot
        let next = session.snapshot(at: now)
        let stateChanged = next.state != previous.state
        let zoneChanged = next.zoneIndex != previous.zoneIndex

        if stateChanged {
            snapshot = next
            handleStateChange(next.state)
        } else if zoneChanged, next.state == .running {
            snapshot = next
            handleZoneChange(next.zoneIndex)
        } else if next.surfaceIndex != previous.surfaceIndex {
            snapshot = next
            if next.state == .running {
                handleSurfaceChange(next.surface)
            }
        } else if displayedSecond(next) != displayedSecond(previous) {
            snapshot = next
        }
    }

    /// The whole second shown in the countdown (`m:ss` with rounding up).
    private func displayedSecond(_ snapshot: SessionSnapshot) -> Int {
        Int(snapshot.remaining.rounded(.up))
    }

    private func handleZoneChange(_ newIndex: Int) {
        guard reward == nil, snapshot.state == .running else { return }
        guard schedule.zones.indices.contains(newIndex) else { return }
        let zone = schedule.zones[newIndex].id
        let gateNumber = newIndex + 1
        // When zone `newIndex` starts, gate `newIndex` (1-based) has just
        // been liberated; the first zone has no predecessor.
        let conqueredGate = newIndex > 0 ? newIndex : nil
        let isLast = newIndex == schedule.count - 1
        speech.announceZone(
            zone,
            surface: snapshot.surface,
            gateNumber: gateNumber,
            conqueredGate: conqueredGate,
            isLast: isLast
        )
        if let conqueredGate {
            showBanner(BannerMessage(text: Strings.gateConquered(conqueredGate), icon: "flag.fill"))
        }
        audio.zoneHorn()
        haptics.zoneChange()
        announce(
            Strings.voiceOverWithSurface(
                Strings.voiceOverZone(zone: zone.displayName, gate: gateNumber, total: schedule.count),
                zone: zone.displayName, surface: snapshot.surface
            ))
        persistActiveSession()
    }

    /// The next surface inside the same area (outside → inside → chewing
    /// surfaces, #6): a short spoken cue, a light tap and a VoiceOver message.
    private func handleSurfaceChange(_ surface: BrushSurface) {
        guard reward == nil else { return }
        speech.announceSurface(surface, zone: snapshot.zone.id)
        haptics.button()
        announce(Strings.brushingCue(zone: snapshot.zone.id.displayName, surface: surface.displayName))
    }

    private func handleStateChange(_ newState: SessionState) {
        switch newState {
        case .paused:
            speech.stop()
            bannerTask?.cancel()
            banner = nil
            audio.pauseMarch()
        case .running:
            guard reward == nil else { return }
            // Reactivate explicitly: the session was released when the app
            // went to the background, and the speech announcement must also
            // work when the march is disabled (#15).
            audio.activateSession()
            audio.resumeMarch()
            speech.announceResume(snapshot.zone.id, surface: snapshot.surface)
        case .finished:
            bannerTask?.cancel()
            banner = nil
            audio.stopMarch()
            finishSession()
        }
    }

    private func finishSession() {
        guard !didFinish, reward == nil else { return }
        didFinish = true
        let result = completeSession(clock.now)
        onActiveSessionChanged?(nil)
        reward = result
        speech.announceFinish()
        audio.triumph()
        haptics.success()
        announce(Strings.voiceOverFinish)
        coinTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 800_000_000)
            guard !Task.isCancelled else { return }
            self?.audio.coin()
        }
    }

    private func showBanner(_ message: BannerMessage) {
        bannerTask?.cancel()
        banner = message
        bannerTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            guard !Task.isCancelled, self?.banner?.id == message.id else { return }
            self?.banner = nil
        }
    }

    // MARK: - Session in progress (#8)

    private func persistActiveSession() {
        guard !didFinish, snapshot.state != .finished else { return }
        let elapsed = snapshot.elapsed
        let total = schedule.totalDuration
        guard elapsed.isFinite, elapsed > 0, total.isFinite, elapsed < total else { return }
        let record = ActiveSessionRecord(schedule: schedule, elapsed: elapsed, savedAt: clock.now)
        onActiveSessionChanged?(record)
        lastPersistedElapsed = elapsed
    }

    private func savePeriodically() {
        guard onActiveSessionChanged != nil else { return }
        let elapsed = snapshot.elapsed
        guard elapsed - lastPersistedElapsed >= periodicSaveInterval else { return }
        persistActiveSession()
    }
}
