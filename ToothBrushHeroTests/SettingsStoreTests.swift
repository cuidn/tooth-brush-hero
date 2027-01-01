import BrushCore
import XCTest

@testable import ToothBrushHero

@MainActor
final class SettingsStoreTests: XCTestCase {

    private func makeStore(
        progress: AppProgress = AppProgress(),
        clock: FakeClock = FakeClock(),
        store: FakeStore = FakeStore(),
        speech: FakeSpeech = FakeSpeech(),
        audio: FakeAudio = FakeAudio()
    ) -> (SettingsStore, ProgressRepository, FakeSpeech, FakeAudio, FakeStore, FakeClock) {
        store.stored = progress
        let repository = ProgressRepository(store: store, clock: clock, options: LaunchOptions())
        let settings = SettingsStore(
            repository: repository, speech: speech, audio: audio, clock: clock)
        return (settings, repository, speech, audio, store, clock)
    }

    func testInitialSettingsApplyToServicesAndSpeechDucksMusic() {
        var progress = AppProgress()
        progress.settings.voiceEnabled = false
        progress.settings.soundEnabled = false
        progress.settings.musicEnabled = false
        let (settings, _, speech, audio, store, _) = makeStore(progress: progress)

        XCTAssertFalse(settings.voiceEnabled)
        XCTAssertFalse(speech.enabled)
        XCTAssertFalse(audio.enabled)
        XCTAssertFalse(audio.musicEnabled)
        XCTAssertTrue(audio.calls.contains("setMusicEnabled:false"))
        XCTAssertEqual(store.saveCount, 0)

        speech.simulateSpeechActivity(true)
        speech.simulateSpeechActivity(false)
        XCTAssertEqual(audio.duckedValues, [true, false])
    }

    func testSettersForwardToServicesAndPersistWithoutNoOpSaves() {
        let (settings, _, speech, audio, store, _) = makeStore()

        settings.setVoiceEnabled(false)
        XCTAssertFalse(settings.voiceEnabled)
        XCTAssertFalse(speech.enabled)
        XCTAssertEqual(speech.calls, ["stop"])
        XCTAssertFalse(store.stored.settings.voiceEnabled)
        XCTAssertEqual(store.saveCount, 1)
        settings.setVoiceEnabled(false)
        XCTAssertEqual(store.saveCount, 1)

        settings.setSoundEnabled(false)
        XCTAssertFalse(settings.soundEnabled)
        XCTAssertFalse(audio.enabled)
        settings.setMusicEnabled(false)
        XCTAssertFalse(settings.musicEnabled)
        XCTAssertTrue(audio.calls.contains("setMusicEnabled:false"))
        settings.setRebrushReminder(true)
        XCTAssertTrue(settings.rebrushReminder)
        XCTAssertTrue(store.stored.settings.rebrushReminder)
        XCTAssertEqual(store.saveCount, 4)
    }

    func testModeChangeClearsPendingSessionAndPersistsOnce() {
        let clock = FakeClock()
        var progress = AppProgress()
        progress.activeSession = ActiveSessionRecord(
            schedule: BrushSchedule(mode: .threeMinutes, zoneDuration: 10),
            elapsed: 30,
            savedAt: clock.now
        )
        let (settings, repository, _, _, store, _) = makeStore(progress: progress, clock: clock)

        settings.setMode(.twoMinutes)
        XCTAssertEqual(settings.mode, .twoMinutes)
        XCTAssertNil(repository.activeSession)
        XCTAssertNil(store.stored.activeSession)
        XCTAssertEqual(store.saveCount, 1)

        settings.setMode(.twoMinutes)
        XCTAssertEqual(store.saveCount, 1)
    }

    func testOnboardingCanBeCompletedAndReplayed() {
        let (settings, _, _, _, store, _) = makeStore()
        XCTAssertFalse(settings.onboardingCompleted)

        settings.completeOnboarding()
        XCTAssertTrue(settings.onboardingCompleted)
        XCTAssertTrue(store.stored.onboardingCompleted)
        XCTAssertEqual(store.saveCount, 1)
        settings.completeOnboarding()
        XCTAssertEqual(store.saveCount, 1)

        settings.replayOnboarding()
        XCTAssertFalse(settings.onboardingCompleted)
        XCTAssertEqual(store.saveCount, 2)
        settings.replayOnboarding()
        XCTAssertEqual(store.saveCount, 2)
    }

    func testParentGateEscalatesPersistsAndClears() {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 12, 20, 0))
        let (settings, _, _, _, store, _) = makeStore(clock: clock)

        XCTAssertEqual(settings.registerParentGateFailure(), 0)
        XCTAssertEqual(settings.registerParentGateFailure(), 0)
        XCTAssertEqual(settings.registerParentGateFailure(), 30, accuracy: 0.001)
        XCTAssertEqual(settings.parentGateRemainingLockout(), 30, accuracy: 0.001)
        XCTAssertEqual(store.stored.parentGate.failedAttempts, 3)

        settings.registerParentGateSuccess()
        XCTAssertEqual(settings.parentGateRemainingLockout(), 0)
        XCTAssertEqual(store.stored.parentGate, ParentGateGuard())
    }

    func testVoiceAvailabilityIsLookedUpAsynchronously() async {
        let speech = FakeSpeech()
        speech.voiceAvailable = false
        let (settings, _, _, _, _, _) = makeStore(speech: speech)
        XCTAssertTrue(settings.isVoiceAvailable)

        await settings.refreshVoiceAvailability()
        XCTAssertFalse(settings.isVoiceAvailable)

        speech.voiceAvailable = true
        await settings.refreshVoiceAvailability()
        XCTAssertTrue(settings.isVoiceAvailable)
    }

    func testResetServicesAppliesDefaultsAndStopsPlayback() {
        var progress = AppProgress()
        progress.settings.voiceEnabled = false
        progress.settings.soundEnabled = false
        progress.settings.musicEnabled = false
        let (settings, repository, speech, audio, _, _) = makeStore(progress: progress)

        repository.reset()
        settings.resetServicesAfterProgressReset()

        XCTAssertTrue(speech.enabled)
        XCTAssertTrue(audio.enabled)
        XCTAssertTrue(audio.musicEnabled)
        XCTAssertTrue(audio.calls.contains("stopMarch"))
        XCTAssertTrue(speech.calls.contains("stop"))
    }

    func testPuzzleGridSizePersistsAndRejectsUnsupportedSizes() {
        let (settings, repository, _, _, store, _) = makeStore()
        XCTAssertEqual(settings.puzzleGridSize, 8)

        settings.setPuzzleGridSize(6)
        XCTAssertEqual(settings.puzzleGridSize, 6)
        XCTAssertEqual(repository.puzzleGridSize, 6)
        XCTAssertEqual(store.stored.settings.puzzleGridSize, 6)
        XCTAssertEqual(store.saveCount, 1)

        settings.setPuzzleGridSize(5)
        XCTAssertEqual(settings.puzzleGridSize, 6, "Unsupported sizes are ignored")
        XCTAssertEqual(store.saveCount, 1)

        settings.setPuzzleGridSize(6)
        XCTAssertEqual(store.saveCount, 1, "Setting the same size is a no-op")
    }
}
