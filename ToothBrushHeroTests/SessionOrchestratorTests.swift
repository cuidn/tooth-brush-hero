import BrushCore
import Combine
import XCTest

@testable import ToothBrushHero

/// Tests for the extracted session orchestration (#14, #15, #17): timer
/// monotonicity, zone announcements, pause/resume/background audio lifecycle,
/// completion exactly once and quit/dismiss.
@MainActor
final class SessionOrchestratorTests: XCTestCase {

    private struct Harness {
        let orchestrator: SessionOrchestrator
        let clock: FakeClock
        let speech: FakeSpeech
        let audio: FakeAudio
        let haptics: FakeHaptics
        let recorder: CompletionRecorder
        let announcements: AnnouncementRecorder
        let activeSessions: ActiveSessionRecorder
        let schedule: BrushSchedule
    }

    private func makeHarness(
        totalSecondsPerZone: TimeInterval = 10,
        restoring: ActiveSessionRecord? = nil
    ) -> Harness {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 12, 20, 0), uptime: 100)
        let speech = FakeSpeech()
        let audio = FakeAudio()
        let haptics = FakeHaptics()
        let recorder = CompletionRecorder()
        let announcements = AnnouncementRecorder()
        let activeSessions = ActiveSessionRecorder()
        let schedule = BrushSchedule(mode: .threeMinutes, zoneDuration: totalSecondsPerZone)
        let orchestrator = SessionOrchestrator(
            schedule: schedule,
            restoring: restoring,
            clock: clock,
            speech: speech,
            audio: audio,
            haptics: haptics,
            onActiveSessionChanged: { activeSessions.update($0) },
            announceForAccessibility: { announcements.announce($0) },
            completeSession: { date in recorder.record(date) }
        )
        return Harness(
            orchestrator: orchestrator,
            clock: clock,
            speech: speech,
            audio: audio,
            haptics: haptics,
            recorder: recorder,
            announcements: announcements,
            activeSessions: activeSessions,
            schedule: schedule
        )
    }

    func testActionIsFirstInSpokenAndVoiceOverCue() {
        for surface in BrushSurface.allCases {
            let message = Strings.voiceOverWithSurface("Test.", zone: "Top left", surface: surface)
            XCTAssertTrue(message.hasPrefix(Strings.brushingCue(zone: "Top left", surface: surface.displayName)))
        }
    }

    // MARK: - Start

    func testStartActivatesAudioAndAnnouncesFirstZone() {
        let h = makeHarness()
        h.orchestrator.start()

        XCTAssertEqual(h.orchestrator.snapshot.state, .running)
        XCTAssertEqual(h.audio.calls, ["activate", "startMarch"])
        XCTAssertEqual(h.speech.calls, ["start:\(h.schedule.zones[0].id.rawValue)"])
        XCTAssertEqual(h.haptics.buttonCount, 1)
        XCTAssertEqual(h.orchestrator.banner?.text, Strings.defendFirstGate)
        XCTAssertEqual(h.orchestrator.banner?.icon, "shield.fill")

        // start() is idempotent.
        h.orchestrator.start()
        XCTAssertEqual(h.audio.calls, ["activate", "startMarch"])
        XCTAssertEqual(h.speech.calls.count, 1)
    }

    // MARK: - Surfaces (#6)

    func testStartAnnouncesTheOutsideFirst() {
        let h = makeHarness()
        h.orchestrator.start()
        XCTAssertEqual(h.speech.announcedSurfaces, [.outer])
        XCTAssertEqual(h.orchestrator.snapshot.surface, .outer)
    }

    func testSurfaceChangesInsideAnAreaAreSpokenFeltAndAnnounced() {
        let h = makeHarness(totalSecondsPerZone: 9)  // 3 s per surface
        h.orchestrator.start()
        let buttonTapsAtStart = h.haptics.buttonCount

        h.clock.advanceUptime(3.0)
        h.orchestrator.tick()
        XCTAssertEqual(h.orchestrator.snapshot.surface, .inner)
        XCTAssertEqual(h.speech.calls.last, "surface:inner")
        XCTAssertEqual(h.haptics.buttonCount, buttonTapsAtStart + 1)
        XCTAssertEqual(
            h.announcements.messages.last,
            Strings.brushingCue(zone: h.schedule.zones[0].id.displayName, surface: BrushSurface.inner.displayName))
        XCTAssertEqual(h.haptics.zoneChangeCount, 0, "a surface change is not a zone change")

        h.clock.advanceUptime(3.0)
        h.orchestrator.tick()
        XCTAssertEqual(h.orchestrator.snapshot.surface, .chewing)
        XCTAssertEqual(h.speech.calls.last, "surface:chewing")

        // Ticking again inside the same surface does not repeat the cue.
        let callCount = h.speech.calls.count
        h.clock.advanceUptime(1.0)
        h.orchestrator.tick()
        XCTAssertEqual(h.speech.calls.count, callCount)
    }

    func testNewAreaAnnouncesItsOwnFirstSurfaceAndNoSeparateSurfaceCue() {
        let h = makeHarness(totalSecondsPerZone: 9)
        h.orchestrator.start()
        h.clock.advanceUptime(9.0)
        h.orchestrator.tick()

        XCTAssertEqual(h.orchestrator.snapshot.zoneIndex, 1)
        XCTAssertEqual(h.orchestrator.snapshot.surface, .outer)
        XCTAssertEqual(h.speech.announcedSurfaces.last, .outer)
        XCTAssertEqual(h.speech.calls.last?.hasPrefix("zone:"), true)
        XCTAssertEqual(h.haptics.zoneChangeCount, 1)
    }

    func testPausedSessionDoesNotAnnounceSurfaces() {
        let h = makeHarness(totalSecondsPerZone: 9)
        h.orchestrator.start()
        h.clock.advanceUptime(2.0)
        h.orchestrator.tick()
        h.orchestrator.pause()
        let callCount = h.speech.calls.count

        h.clock.advanceUptime(30)
        h.orchestrator.tick()
        XCTAssertEqual(h.speech.calls.count, callCount)
        XCTAssertEqual(h.orchestrator.snapshot.surface, .outer)
    }

    func testResumeMentionsTheCurrentSurface() {
        let h = makeHarness(totalSecondsPerZone: 9)
        h.orchestrator.start()
        h.clock.advanceUptime(4.0)
        h.orchestrator.tick()
        h.orchestrator.pause()
        h.orchestrator.resume()
        XCTAssertEqual(h.speech.announcedSurfaces.last, .inner)
    }

    func testRestoredResumeAnnouncesSavedSurfaceWithVoiceDisabled() {
        let record = ActiveSessionRecord(
            schedule: BrushSchedule(mode: .threeMinutes, zoneDuration: 9),
            elapsed: 4,
            savedAt: TestCalendar.date(2025, 5, 12, 20, 0)
        )
        let h = makeHarness(restoring: record)
        h.speech.enabled = false
        h.orchestrator.start()
        XCTAssertTrue(h.announcements.messages.isEmpty)
        h.orchestrator.resume()
        XCTAssertTrue(h.announcements.messages.last?.contains(BrushSurface.inner.displayName) == true)
    }

    // MARK: - Timing (#14)

    func testTickAdvancesElapsedUsingMonotonicUptime() {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advanceUptime(0.05)
        h.orchestrator.tick()
        // The published snapshot only changes when the displayed second
        // changes (#11); the live value is read by the ring instead.
        XCTAssertEqual(h.orchestrator.snapshot.elapsed, 0, accuracy: 0.0001)
        XCTAssertEqual(h.orchestrator.progressNow(), 0.05 / 60, accuracy: 0.0001)

        h.clock.advanceUptime(0.95)
        h.orchestrator.tick()
        XCTAssertEqual(h.orchestrator.snapshot.elapsed, 1.0, accuracy: 0.0001)
        XCTAssertEqual(h.orchestrator.snapshot.remaining, 59.0, accuracy: 0.0001)
    }

    // MARK: - Publish only on visible change (#11)

    func testSnapshotPublishesOnlyWhenDisplayedSecondChanges() {
        let h = makeHarness()
        h.orchestrator.start()
        let initialSnapshot = h.orchestrator.snapshot

        var publishes = 0
        let cancellable = h.orchestrator.objectWillChange.sink { publishes += 1 }
        defer { cancellable.cancel() }

        // 0.2 s into the same displayed second: no publish, snapshot identical.
        h.clock.advanceUptime(0.2)
        h.orchestrator.tick()
        XCTAssertEqual(publishes, 0, "No visible change must not publish a new snapshot")
        XCTAssertEqual(h.orchestrator.snapshot, initialSnapshot)

        // Crossing the second boundary changes the countdown: exactly one publish.
        h.clock.advanceUptime(0.8)
        h.orchestrator.tick()
        XCTAssertEqual(publishes, 1)
        XCTAssertEqual(h.orchestrator.snapshot.elapsed, 1.0, accuracy: 0.0001)
    }

    func testProgressNowTracksTheLiveSessionWithoutPublishing() {
        XCTAssertEqual(
            makeHarness().orchestrator.progressNow(),
            0,
            accuracy: 0.0001
        )
        let h = makeHarness()
        h.orchestrator.start()
        let posted = h.orchestrator.snapshot
        h.clock.advanceUptime(0.5)
        h.orchestrator.tick()
        XCTAssertEqual(h.orchestrator.progressNow(), 0.5 / 60, accuracy: 0.0001)
        XCTAssertEqual(h.orchestrator.snapshot, posted, "The published snapshot must stay on the displayed second")
    }

    func testLiveElapsedTracksTheRunningSession() {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advanceUptime(3.4)
        h.orchestrator.tick()
        XCTAssertEqual(h.orchestrator.liveElapsed, 3.4, accuracy: 0.0001)
    }

    func testWallClockJumpDoesNotAffectTheSessionTimer() {
        let h = makeHarness()
        h.orchestrator.start()

        // The user sets the system clock three minutes forward; uptime does
        // not move, so the session must not finish (#14).
        h.clock.advanceWallClock(180)
        h.orchestrator.tick()
        XCTAssertEqual(h.orchestrator.snapshot.state, .running)
        XCTAssertEqual(h.orchestrator.snapshot.elapsed, 0, accuracy: 0.0001)
        XCTAssertTrue(h.recorder.dates.isEmpty)

        // The monotonic clock is what counts.
        h.clock.advanceUptime(5)
        h.orchestrator.tick()
        XCTAssertEqual(h.orchestrator.snapshot.elapsed, 5, accuracy: 0.0001)
    }

    // MARK: - Zones

    func testZoneChangeAnnouncesConqueredGateAndPlaysHorn() {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advanceUptime(10.1)
        h.orchestrator.tick()

        XCTAssertEqual(h.orchestrator.snapshot.zoneIndex, 1)
        let secondZone = h.schedule.zones[1].id
        XCTAssertTrue(
            h.speech.calls.contains("zone:\(secondZone.rawValue):2:1:false"),
            "Unexpected speech calls: \(h.speech.calls)"
        )
        XCTAssertTrue(h.audio.calls.contains("zoneHorn"))
        XCTAssertEqual(h.haptics.zoneChangeCount, 1)
        XCTAssertEqual(h.orchestrator.banner?.text, Strings.gateConquered(1))
    }

    func testLastZoneAnnouncementMarksTheFinalGate() {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advanceUptime(50.1)
        h.orchestrator.tick()

        XCTAssertEqual(h.orchestrator.snapshot.zoneIndex, 5)
        let lastZone = h.schedule.zones[5].id
        XCTAssertTrue(
            h.speech.calls.contains("zone:\(lastZone.rawValue):6:5:true"),
            "Unexpected speech calls: \(h.speech.calls)"
        )
    }

    // MARK: - Pause / resume

    func testPauseFreezesElapsedAndStopsSpeechAndMarch() {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advanceUptime(2)
        h.orchestrator.tick()

        h.orchestrator.pause()
        XCTAssertEqual(h.orchestrator.snapshot.state, .paused)
        XCTAssertTrue(h.audio.calls.contains("pauseMarch"))
        XCTAssertTrue(h.speech.calls.contains("stop"))
        XCTAssertNil(h.orchestrator.banner)

        // Time keeps passing while paused, but elapsed stays frozen.
        h.clock.advanceUptime(30)
        h.orchestrator.tick()
        XCTAssertEqual(h.orchestrator.snapshot.elapsed, 2, accuracy: 0.0001)
        XCTAssertEqual(h.orchestrator.snapshot.state, .paused)

        h.orchestrator.resume()
        XCTAssertEqual(h.orchestrator.snapshot.state, .running)
        XCTAssertTrue(h.audio.calls.contains("resumeMarch"))
        let firstZone = h.schedule.zones[0].id
        XCTAssertTrue(h.speech.calls.contains("resume:\(firstZone.rawValue)"))

        h.clock.advanceUptime(1)
        h.orchestrator.tick()
        XCTAssertEqual(h.orchestrator.snapshot.elapsed, 3, accuracy: 0.0001)
    }

    func testPauseAndResumeAreIgnoredInTheWrongState() {
        let h = makeHarness()
        h.orchestrator.resume()  // not paused yet
        XCTAssertEqual(h.orchestrator.snapshot.state, .running)
        XCTAssertTrue(h.audio.calls.isEmpty)

        h.orchestrator.start()
        h.orchestrator.pause()
        let callsAfterPause = h.audio.calls
        h.orchestrator.pause()  // already paused
        XCTAssertEqual(h.audio.calls, callsAfterPause)
        XCTAssertEqual(h.orchestrator.snapshot.state, .paused)
    }

    // MARK: - Background / stop / quit (#15)

    func testBackgroundPausesAndReleasesTheAudioSession() {
        let h = makeHarness()
        h.orchestrator.start()

        h.orchestrator.applicationDidEnterBackground()
        XCTAssertEqual(h.orchestrator.snapshot.state, .paused)
        XCTAssertTrue(h.audio.calls.contains("pauseMarch"))
        XCTAssertTrue(h.audio.calls.contains("deactivate"))
        XCTAssertTrue(h.speech.calls.contains("stop"))
        // The march is paused before the session is released.
        let pauseIndex = h.audio.calls.firstIndex(of: "pauseMarch")
        let deactivateIndex = h.audio.calls.firstIndex(of: "deactivate")
        XCTAssertNotNil(pauseIndex)
        XCTAssertNotNil(deactivateIndex)
        XCTAssertLessThan(pauseIndex!, deactivateIndex!)
    }

    func testStopStopsSpeechAndMarchAndIsSafeToRepeat() {
        let h = makeHarness()
        h.orchestrator.start()
        h.orchestrator.stop()
        XCTAssertTrue(h.audio.calls.contains("stopMarch"))
        XCTAssertTrue(h.audio.calls.contains("deactivate"))
        XCTAssertTrue(h.speech.calls.contains("stop"))

        // A second call (e.g. onDisappear after quit) must be harmless.
        h.orchestrator.stop()
        XCTAssertNil(h.orchestrator.reward)
        XCTAssertEqual(h.orchestrator.snapshot.state, .running)
    }

    func testQuitStopsEverythingAndCallsOnDismiss() {
        let h = makeHarness()
        h.orchestrator.start()
        var dismissed = false
        h.orchestrator.onDismiss = { dismissed = true }

        h.orchestrator.quit()
        XCTAssertTrue(dismissed)
        XCTAssertTrue(h.audio.calls.contains("stopMarch"))
        XCTAssertTrue(h.audio.calls.contains("deactivate"))
        XCTAssertTrue(h.speech.calls.contains("stop"))
    }

    // MARK: - Completion

    func testFinishAwardsOnceAndPlaysTriumph() {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advance(60)
        h.orchestrator.tick()

        XCTAssertEqual(h.orchestrator.snapshot.state, .finished)
        XCTAssertNotNil(h.orchestrator.reward)
        XCTAssertEqual(h.recorder.dates.count, 1)
        XCTAssertEqual(h.recorder.dates.first, h.clock.now)
        XCTAssertTrue(h.speech.calls.contains("finish"))
        XCTAssertTrue(h.audio.calls.contains("stopMarch"))
        XCTAssertTrue(h.audio.calls.contains("triumph"))
        XCTAssertEqual(h.haptics.successCount, 1)
        XCTAssertNil(h.orchestrator.banner)

        // Further ticks must not award a second time.
        h.clock.advance(5)
        h.orchestrator.tick()
        XCTAssertEqual(h.recorder.dates.count, 1)
        XCTAssertEqual(h.haptics.successCount, 1)
        XCTAssertEqual(h.audio.calls.filter { $0 == "triumph" }.count, 1)
    }

    func testCoinPlaysAfterTheFinishDelay() async throws {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advance(60)
        h.orchestrator.tick()

        XCTAssertFalse(h.audio.calls.contains("coin"))
        try await Task.sleep(nanoseconds: 1_100_000_000)
        XCTAssertTrue(h.audio.calls.contains("coin"))
    }

    func testFinishDateUsesWallClockAtCompletion() {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advanceWallClock(60)
        h.clock.advanceUptime(60)
        h.orchestrator.tick()
        XCTAssertEqual(h.recorder.dates.first, h.clock.now)
    }

    // MARK: - Session in progress (#8)

    func testPauseAndBackgroundPersistTheActiveSession() {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advance(2)
        h.orchestrator.tick()
        XCTAssertTrue(h.activeSessions.records.isEmpty, "Nothing is saved before a pause/zone change")

        h.orchestrator.pause()
        let paused = h.activeSessions.lastRecord
        XCTAssertEqual(paused?.elapsed ?? -1, 2, accuracy: 0.0001)
        XCTAssertEqual(paused?.schedule, h.schedule)
        XCTAssertEqual(paused?.savedAt, h.clock.now)

        h.orchestrator.resume()
        h.clock.advance(10)
        h.orchestrator.tick()
        h.orchestrator.applicationDidEnterBackground()
        let background = h.activeSessions.lastRecord
        XCTAssertEqual(background?.elapsed ?? -1, 12, accuracy: 0.0001)
        XCTAssertEqual(background?.savedAt, h.clock.now)
    }

    func testZoneChangeAndPeriodicTickSaveTheActiveSession() {
        let h = makeHarness()
        h.orchestrator.start()

        h.clock.advance(10.1)
        h.orchestrator.tick()
        XCTAssertEqual(h.activeSessions.lastRecord?.elapsed ?? -1, 10.1, accuracy: 0.0001)

        // 5 completely brushed seconds later the periodic save fires.
        h.clock.advance(5)
        h.orchestrator.tick()
        XCTAssertEqual(h.activeSessions.lastRecord?.elapsed ?? -1, 15.1, accuracy: 0.0001)

        // Less than 5 s later it does not save again.
        let savesBefore = h.activeSessions.records.count
        h.clock.advance(3)
        h.orchestrator.tick()
        XCTAssertEqual(h.activeSessions.records.count, savesBefore)
    }

    func testQuitClearsTheActiveSession() {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advance(2)
        h.orchestrator.pause()
        XCTAssertNotNil(h.activeSessions.lastRecord)

        h.orchestrator.quit()
        XCTAssertNil(h.activeSessions.lastRecord)
        XCTAssertEqual(h.activeSessions.clearCount, 1)
    }

    func testFinishClearsTheActiveSessionAndDoesNotSaveAfterwards() {
        let h = makeHarness()
        h.orchestrator.start()
        h.clock.advance(60)
        h.orchestrator.tick()

        XCTAssertNil(h.activeSessions.lastRecord, "Completion consumes the saved session")
        XCTAssertEqual(h.activeSessions.clearCount, 1)
        XCTAssertEqual(h.recorder.dates.count, 1)

        let countAfterFinish = h.activeSessions.records.count
        h.clock.advance(10)
        h.orchestrator.tick()
        h.orchestrator.applicationDidEnterBackground()
        XCTAssertEqual(h.activeSessions.records.count, countAfterFinish)
    }

    func testRestoredSessionWaitsPausedAndContinuesOnResume() {
        let record = ActiveSessionRecord(
            schedule: BrushSchedule(mode: .threeMinutes, zoneDuration: 10),
            elapsed: 20,
            savedAt: TestCalendar.date(2025, 5, 12, 20, 0)
        )
        let h = makeHarness(restoring: record)

        XCTAssertEqual(h.orchestrator.snapshot.state, .paused)
        XCTAssertEqual(h.orchestrator.snapshot.elapsed, 20, accuracy: 0.0001)
        XCTAssertEqual(h.orchestrator.schedule, record.schedule)

        // start() must not start audio/speech for a restored session.
        h.orchestrator.start()
        XCTAssertTrue(h.audio.calls.isEmpty)
        XCTAssertTrue(h.speech.calls.isEmpty)

        h.orchestrator.resume()
        XCTAssertEqual(h.orchestrator.snapshot.state, .running)
        XCTAssertTrue(h.audio.calls.contains("activate"))
        XCTAssertTrue(h.audio.calls.contains("resumeMarch"))
        let zone = h.schedule.zones[h.orchestrator.snapshot.zoneIndex].id
        XCTAssertTrue(h.speech.calls.contains("resume:\(zone.rawValue)"))

        h.clock.advanceUptime(5)
        h.orchestrator.tick()
        XCTAssertEqual(h.orchestrator.snapshot.elapsed, 25, accuracy: 0.0001)
        XCTAssertEqual(h.activeSessions.lastRecord?.elapsed ?? -1, 25, accuracy: 0.0001)
    }

    func testRestoredSessionFinishesOnlyOnce() {
        let record = ActiveSessionRecord(
            schedule: BrushSchedule(mode: .threeMinutes, zoneDuration: 10),
            elapsed: 55,
            savedAt: TestCalendar.date(2025, 5, 12, 20, 0)
        )
        let h = makeHarness(restoring: record)
        h.orchestrator.start()
        h.orchestrator.resume()
        h.clock.advance(5)
        h.orchestrator.tick()

        XCTAssertEqual(h.orchestrator.snapshot.state, .finished)
        XCTAssertEqual(h.recorder.dates.count, 1)
        XCTAssertNil(h.activeSessions.lastRecord)

        h.clock.advance(10)
        h.orchestrator.tick()
        XCTAssertEqual(h.recorder.dates.count, 1)
    }

    func testInvalidRestoreRecordFallsBackToAFreshSession() {
        let record = ActiveSessionRecord(
            schedule: BrushSchedule(mode: .threeMinutes, zoneDuration: 10),
            elapsed: 60,  // at total: invalid
            savedAt: TestCalendar.date(2025, 5, 12, 20, 0)
        )
        let h = makeHarness(restoring: record)
        XCTAssertEqual(h.orchestrator.snapshot.state, .running)
        XCTAssertEqual(h.orchestrator.snapshot.elapsed, 0, accuracy: 0.0001)
    }

    // MARK: - VoiceOver announcements (#9)

    func testStartZoneChangeAndFinishPostAccessibilityAnnouncements() {
        let h = makeHarness()
        h.speech.enabled = false
        h.orchestrator.start()
        let firstZone = h.schedule.zones[0].id.displayName
        XCTAssertEqual(
            h.announcements.messages.first,
            Strings.voiceOverWithSurface(
                Strings.voiceOverStart(zone: firstZone, gateCount: h.schedule.count), zone: firstZone, surface: .outer)
        )

        h.clock.advanceUptime(10.1)
        h.orchestrator.tick()
        let secondZone = h.schedule.zones[1].id.displayName
        XCTAssertTrue(
            h.announcements.messages.contains(
                Strings.voiceOverWithSurface(
                    Strings.voiceOverZone(zone: secondZone, gate: 2, total: h.schedule.count), zone: secondZone,
                    surface: .outer)
            ),
            "Unexpected announcements: \(h.announcements.messages)"
        )

        h.clock.advance(49.9)
        h.orchestrator.tick()
        XCTAssertTrue(
            h.announcements.messages.contains(Strings.voiceOverFinish),
            "Unexpected announcements: \(h.announcements.messages)"
        )
    }

    func testPauseAndResumePostAccessibilityAnnouncements() {
        let h = makeHarness()
        h.speech.enabled = false
        h.orchestrator.start()
        h.orchestrator.pause()
        XCTAssertTrue(h.announcements.messages.contains(Strings.voiceOverPause))
        h.orchestrator.resume()
        XCTAssertTrue(
            h.announcements.messages.contains(
                Strings.voiceOverWithSurface(
                    Strings.voiceOverResume(zone: h.schedule.zones[0].id.displayName),
                    zone: h.schedule.zones[0].id.displayName, surface: .outer)
            )
        )
    }
}
