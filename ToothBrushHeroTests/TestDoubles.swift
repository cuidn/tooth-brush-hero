import BrushCore
import Foundation

@testable import ToothBrushHero

/// Controllable clock for unit tests (#14, #17). `uptime` is the monotonic
/// session timer, `now` the wall clock used for calendar days/lockouts.
final class FakeClock: AppClock {
    var now: Date
    var uptime: TimeInterval

    init(now: Date = TestCalendar.date(2025, 5, 12, 20, 0), uptime: TimeInterval = 100) {
        self.now = now
        self.uptime = uptime
    }

    /// Moves both clocks forward (the normal case).
    func advance(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
        uptime += seconds
    }

    func advanceUptime(_ seconds: TimeInterval) {
        uptime += seconds
    }

    func advanceWallClock(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
    }
}

enum TestError: Error, Equatable {
    case saveFailed
    case loadFailed
}

/// In-memory `ProgressStore` with controllable failures.
final class FakeStore: ProgressStore {
    var stored: AppProgress
    var loadError: Error?
    var saveError: Error?
    private(set) var loadCount = 0
    private(set) var saveCount = 0
    private(set) var resetCount = 0

    init(progress: AppProgress = AppProgress()) {
        self.stored = progress
    }

    func load() throws -> AppProgress {
        loadCount += 1
        if let loadError { throw loadError }
        return stored
    }

    func save(_ progress: AppProgress) throws {
        saveCount += 1
        if let saveError { throw saveError }
        stored = progress
    }

    func reset() {
        resetCount += 1
        stored = AppProgress()
    }
}

/// Records every voice-coach call.
@MainActor
final class FakeSpeech: SpeechAnnouncing {
    var enabled = true
    /// Read off the main actor by `AppModel.refreshVoiceAvailability()`; tests only mutate it on the main actor.
    nonisolated(unsafe) var voiceAvailable = true
    var onSpeechActivityChanged: ((Bool) -> Void)?
    private(set) var calls: [String] = []
    private(set) var spokenTexts: [String] = []

    func speak(_ text: String) {
        calls.append("speak")
        spokenTexts.append(text)
    }

    func stop() {
        calls.append("stop")
    }

    /// Surfaces announced together with start/zone/resume announcements, in order.
    private(set) var announcedSurfaces: [BrushSurface] = []

    func announceStart(firstZone: ZoneID, surface: BrushSurface) {
        calls.append("start:\(firstZone.rawValue)")
        announcedSurfaces.append(surface)
    }

    func announceZone(_ zone: ZoneID, surface: BrushSurface, gateNumber: Int, conqueredGate: Int?, isLast: Bool) {
        calls.append("zone:\(zone.rawValue):\(gateNumber):\(conqueredGate.map(String.init) ?? "-"):\(isLast)")
        announcedSurfaces.append(surface)
    }

    func announceResume(_ zone: ZoneID, surface: BrushSurface) {
        calls.append("resume:\(zone.rawValue)")
        announcedSurfaces.append(surface)
    }

    func announceSurface(_ surface: BrushSurface, zone: ZoneID) {
        calls.append("surface:\(surface.rawValue)")
    }

    func announceFinish() {
        calls.append("finish")
    }

    func simulateSpeechActivity(_ speaking: Bool) {
        onSpeechActivityChanged?(speaking)
    }
}

/// Records every audio/effects call.
@MainActor
final class FakeAudio: AudioPlaying {
    var enabled = true
    var musicEnabled = true
    private(set) var calls: [String] = []
    private(set) var duckedValues: [Bool] = []

    func activateSession() { calls.append("activate") }
    func deactivateSession() { calls.append("deactivate") }
    func zoneHorn() { calls.append("zoneHorn") }
    func triumph() { calls.append("triumph") }
    func coin() { calls.append("coin") }
    func startMarch() { calls.append("startMarch") }
    func pauseMarch() { calls.append("pauseMarch") }
    func resumeMarch() { calls.append("resumeMarch") }
    func stopMarch() { calls.append("stopMarch") }

    func duckMusic(_ ducked: Bool) {
        duckedValues.append(ducked)
    }

    func setMusicEnabled(_ enabled: Bool) {
        musicEnabled = enabled
        calls.append("setMusicEnabled:\(enabled)")
    }
}

/// Counts haptic events.
@MainActor
final class FakeHaptics: HapticFeedback {
    private(set) var buttonCount = 0
    private(set) var zoneChangeCount = 0
    private(set) var successCount = 0

    func button() { buttonCount += 1 }
    func zoneChange() { zoneChangeCount += 1 }
    func success() { successCount += 1 }
}

/// Fake AVAudioSession wrapper for `AudioCoordinator` lifecycle tests.
@MainActor
final class FakeAudioSession: AudioSessionProviding {
    private(set) var configureCount = 0
    private(set) var setActiveCalls: [(active: Bool, notifyOthers: Bool)] = []
    var errorToThrow: Error?

    func configureForPlayback() {
        configureCount += 1
    }

    func setActive(_ active: Bool, notifyOthersOnDeactivation: Bool) throws {
        if let errorToThrow { throw errorToThrow }
        setActiveCalls.append((active, notifyOthersOnDeactivation))
    }
}

/// Fake notification source for `AudioCoordinator` interruption tests.
@MainActor
final class FakeAudioSessionEvents: AudioSessionEventProviding {
    var onInterruptionBegan: (() -> Void)?
    var onInterruptionEnded: ((Bool) -> Void)?
    var onOldDeviceUnavailable: (() -> Void)?

    func simulateInterruptionBegan() { onInterruptionBegan?() }
    func simulateInterruptionEnded(shouldResume: Bool) { onInterruptionEnded?(shouldResume) }
    func simulateOldDeviceUnavailable() { onOldDeviceUnavailable?() }
}

/// Persists the dates passed to `completeSession` and counts calls.
final class CompletionRecorder {
    private(set) var dates: [Date] = []

    func record(_ date: Date) -> CompletionReward {
        dates.append(date)
        return CompletionReward(
            coinsEarned: 1,
            totalCoins: 1,
            currentStreak: 1,
            bestStreak: 1,
            newBadges: [.ersteBuerste],
            daySessions: 1,
            isFirstToday: true
        )
    }
}

/// Fixed local calendar (Europe/Berlin) so day keys are deterministic.
enum TestCalendar {
    static func berlin() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        calendar.locale = Locale(identifier: "de_DE")
        return calendar
    }

    static func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int = 20, _ minute: Int = 0) -> Date {
        let calendar = berlin()
        let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
        return calendar.date(from: components)!
    }
}

/// Records VoiceOver announcements posted by the orchestrator (#9).
final class AnnouncementRecorder {
    private(set) var messages: [String] = []

    func announce(_ message: String) {
        messages.append(message)
    }
}

/// Records active-session persistence callbacks (#8). `nil` entries represent
/// a cleared record (quit / consumed on completion).
final class ActiveSessionRecorder {
    private(set) var records: [ActiveSessionRecord?] = []

    var lastRecord: ActiveSessionRecord? { records.last ?? nil }
    var clearCount: Int { records.filter { $0 == nil }.count }

    func update(_ record: ActiveSessionRecord?) {
        records.append(record)
    }
}

/// A `ProcessInfo` with a fixed environment, for launch-option tests.
final class StubProcessInfo: ProcessInfo, @unchecked Sendable {
    private let stubbed: [String: String]

    init(_ environment: [String: String]) {
        stubbed = environment
        super.init()
    }

    override var environment: [String: String] { stubbed }
}
