import AVFoundation
import Foundation

/// Thin wrapper around `AVAudioSession` so `AudioCoordinator` can be tested
/// with a fake (#15, #17).
@MainActor
protocol AudioSessionProviding: AnyObject {
    func configureForPlayback()
    func setActive(_ active: Bool, notifyOthersOnDeactivation: Bool) throws
}

@MainActor
final class SystemAudioSession: AudioSessionProviding {
    func configureForPlayback() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default, options: [.duckOthers])
    }

    func setActive(_ active: Bool, notifyOthersOnDeactivation: Bool) throws {
        let session = AVAudioSession.sharedInstance()
        if active {
            try session.setActive(true)
        } else {
            try session.setActive(
                false,
                options: notifyOthersOnDeactivation ? [.notifyOthersOnDeactivation] : []
            )
        }
    }
}

/// Decouples AVAudioSession notifications from the coordinator so tests can
/// simulate interruptions and route changes (#15).
@MainActor
protocol AudioSessionEventProviding: AnyObject {
    var onInterruptionBegan: (() -> Void)? { get set }
    var onInterruptionEnded: ((Bool) -> Void)? { get set }
    var onOldDeviceUnavailable: (() -> Void)? { get set }
}

@MainActor
final class SystemAudioSessionEvents: AudioSessionEventProviding {
    var onInterruptionBegan: (() -> Void)?
    var onInterruptionEnded: ((Bool) -> Void)?
    var onOldDeviceUnavailable: (() -> Void)?

    /// Only touched in `init` and `deinit`, which never run concurrently.
    private nonisolated(unsafe) var observers: [NSObjectProtocol] = []

    init() {
        let center = NotificationCenter.default
        observers.append(
            center.addObserver(
                forName: AVAudioSession.interruptionNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let info = notification.userInfo,
                    let rawType = info[AVAudioSessionInterruptionTypeKey] as? UInt,
                    let type = AVAudioSession.InterruptionType(rawValue: rawType)
                else { return }
                let rawOptions = info[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
                let shouldResume = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
                    .contains(.shouldResume)
                // Delivered on the main queue (see `queue: .main`).
                MainActor.assumeIsolated {
                    switch type {
                    case .began:
                        self?.onInterruptionBegan?()
                    case .ended:
                        self?.onInterruptionEnded?(shouldResume)
                    @unknown default:
                        break
                    }
                }
            }
        )
        observers.append(
            center.addObserver(
                forName: AVAudioSession.routeChangeNotification,
                object: nil,
                queue: .main
            ) { [weak self] notification in
                guard let info = notification.userInfo,
                    let rawReason = info[AVAudioSessionRouteChangeReasonKey] as? UInt,
                    let reason = AVAudioSession.RouteChangeReason(rawValue: rawReason)
                else { return }
                if reason == .oldDeviceUnavailable {
                    MainActor.assumeIsolated { self?.onOldDeviceUnavailable?() }
                }
            }
        )
    }

    deinit {
        for observer in observers {
            NotificationCenter.default.removeObserver(observer)
        }
    }
}

/// Owns the audio session, the preloaded short effects (zone horn, triumph,
/// coin) and the looping Roman march.
///
/// Lifecycle (#15): the session is activated on start/resume, deactivated
/// with `.notifyOthersOnDeactivation` when the session screen is left or the
/// app goes to the background (so other apps' audio is not ducked forever),
/// and interruption/route-change notifications are handled by activating or
/// pausing the march again.
@MainActor
final class AudioCoordinator: AudioPlaying {
    /// Short effects on/off.
    var enabled = true
    /// March during brushing on/off.
    var musicEnabled = true

    private let session: AudioSessionProviding
    private let events: AudioSessionEventProviding
    private let makeMusicPlayer: () -> AVAudioPlayer?

    private var effectPlayers: [String: AVAudioPlayer] = [:]
    private var musicPlayer: AVAudioPlayer?
    private var musicDucked = false
    private var sessionConfigured = false
    private var sessionActive = false
    private var interruptionPolicy = AudioInterruptionPolicy()

    private let musicVolume: Float = 0.50
    private let duckedMusicVolume: Float = 0.14

    init(
        session: AudioSessionProviding = SystemAudioSession(),
        events: AudioSessionEventProviding? = nil,
        makeMusicPlayer: @escaping () -> AVAudioPlayer? = {
            guard let url = Bundle.main.url(forResource: "march", withExtension: "wav") else { return nil }
            return try? AVAudioPlayer(contentsOf: url)
        }
    ) {
        self.session = session
        self.makeMusicPlayer = makeMusicPlayer
        let resolvedEvents = events ?? SystemAudioSessionEvents()
        self.events = resolvedEvents
        resolvedEvents.onInterruptionBegan = { [weak self] in self?.interruptionBegan() }
        resolvedEvents.onInterruptionEnded = { [weak self] shouldResume in
            self?.interruptionEnded(shouldResume: shouldResume)
        }
        resolvedEvents.onOldDeviceUnavailable = { [weak self] in self?.oldDeviceUnavailable() }
    }

    // MARK: - Audio session lifecycle

    func activateSession() {
        if !sessionConfigured {
            session.configureForPlayback()
            sessionConfigured = true
        }
        guard !sessionActive else { return }
        do {
            try session.setActive(true, notifyOthersOnDeactivation: false)
            sessionActive = true
        } catch {
            sessionActive = false
        }
    }

    func deactivateSession() {
        guard sessionActive else { return }
        do {
            try session.setActive(false, notifyOthersOnDeactivation: true)
        } catch {
            // Nothing else we can do; mark inactive so the next start retries.
        }
        sessionActive = false
    }

    // MARK: - Short effects

    func zoneHorn() {
        play("zone_horn", volume: 0.9)
    }

    func triumph() {
        play("triumph", volume: 1.0)
    }

    func coin() {
        play("coin", volume: 0.9)
    }

    private func play(_ name: String, volume: Float) {
        guard enabled else { return }
        activateSession()
        guard let player = effectPlayer(named: name) else { return }
        player.volume = volume
        player.currentTime = 0
        player.play()
    }

    private func effectPlayer(named name: String) -> AVAudioPlayer? {
        if let cached = effectPlayers[name] {
            return cached
        }
        guard let url = Bundle.main.url(forResource: name, withExtension: "wav"),
            let player = try? AVAudioPlayer(contentsOf: url)
        else {
            return nil
        }
        player.prepareToPlay()
        effectPlayers[name] = player
        return player
    }

    // MARK: - Roman march

    /// Starts the looping 30 s march (or continues from the current position
    /// if it was only paused).
    func startMarch() {
        guard musicEnabled else { return }
        activateSession()
        if musicPlayer == nil {
            guard let player = makeMusicPlayer() else {
                return
            }
            player.numberOfLoops = -1
            player.volume = musicDucked ? duckedMusicVolume : musicVolume
            player.prepareToPlay()
            musicPlayer = player
        }
        musicPlayer?.play()
    }

    func pauseMarch() {
        musicPlayer?.pause()
    }

    func resumeMarch() {
        startMarch()
    }

    /// Stops the march and rewinds it for the next session.
    func stopMarch() {
        musicPlayer?.stop()
        musicPlayer?.currentTime = 0
    }

    /// Lowers the march while the German voice coach is speaking.
    func duckMusic(_ ducked: Bool) {
        musicDucked = ducked
        musicPlayer?.setVolume(ducked ? duckedMusicVolume : musicVolume, fadeDuration: 0.15)
    }

    /// Applies a settings change immediately (stops the music when disabled).
    func setMusicEnabled(_ enabled: Bool) {
        musicEnabled = enabled
        if !enabled {
            stopMarch()
        }
    }

    // MARK: - Interruptions and route changes

    private func interruptionBegan() {
        let action = interruptionPolicy.began(musicIsPlaying: musicPlayer?.isPlaying ?? false)
        if action == .pauseMusic {
            musicPlayer?.pause()
        }
        // The system has deactivated our session for the interruption.
        sessionActive = false
    }

    private func interruptionEnded(shouldResume: Bool) {
        let action = interruptionPolicy.ended(
            shouldResume: shouldResume,
            musicEnabled: musicEnabled
        )
        if action == .activateSessionAndResumeMusic {
            activateSession()
            musicPlayer?.play()
        }
    }

    private func oldDeviceUnavailable() {
        // Headphones were unplugged: do not blast the march through the
        // speaker. The next resume/start will continue it.
        musicPlayer?.pause()
    }
}
