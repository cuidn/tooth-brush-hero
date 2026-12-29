import BrushCore
import XCTest

@testable import ToothBrushHero

/// App-layer tests for `AppModel`: dependency injection, settings, reward
/// persistence, midnight/time-zone refresh and the parent-gate guard (#17).
@MainActor
final class AppModelTests: XCTestCase {

    func testScheduleSubtitleUsesActualDurationAndZoneCount() {
        XCTAssertEqual(Strings.modeSubtitle(for: .standardTwoMinutes), "2 minutes · 4 areas")
        XCTAssertEqual(Strings.modeSubtitle(for: .standardThreeMinutes), "3 minutes · 6 areas")
        let custom = BrushSchedule(zones: [
            BrushZone(id: .obenLinks, duration: 50),
            BrushZone(id: .obenRechts, duration: 50),
            BrushZone(id: .untenLinks, duration: 50),
        ])
        XCTAssertEqual(Strings.modeSubtitle(for: custom), "2 minutes 30 seconds · 3 areas")
        let fractional = BrushSchedule(zones: [BrushZone(id: .obenLinks, duration: 0.3)])
        XCTAssertEqual(Strings.modeSubtitle(for: fractional), "1 second · 1 area")
    }

    func testUnlockRequirementCopyUsesDeclaredThresholds() {
        for badge in BadgeID.allCases {
            XCTAssertFalse(badge.detail.isEmpty)
            if badge.requirement != .twoSessionsInOneDay {
                XCTAssertTrue(badge.detail.contains(String(badge.requirement.target)))
            }
        }
        for requirement in GearCatalog.requirements.compactMap({ $0 }) {
            XCTAssertTrue(requirement.localizedDetail.contains(String(requirement.target)))
        }
    }

    @MainActor
    private func makeModel(
        progress: AppProgress = AppProgress(),
        calendar: Calendar? = TestCalendar.berlin(),
        speech: FakeSpeech = FakeSpeech(),
        audio: FakeAudio = FakeAudio(),
        haptics: FakeHaptics = FakeHaptics(),
        store: FakeStore = FakeStore(),
        clock: FakeClock = FakeClock(),
        seedProgress: Bool = true,
        processInfo: ProcessInfo = .processInfo
    ) -> (AppModel, FakeClock, FakeSpeech, FakeAudio, FakeHaptics, FakeStore) {
        // Relaunch tests pass seedProgress: false so the store keeps what the
        // previous app instance persisted.
        if seedProgress {
            store.stored = progress
        }
        let model = AppModel(
            store: store,
            calendar: calendar,
            clock: clock,
            processInfo: processInfo,
            speech: speech,
            audio: audio,
            haptics: haptics
        )
        return (model, clock, speech, audio, haptics, store)
    }

    // MARK: - Dependency injection / settings

    @MainActor
    func testInitAppliesPersistedSettingsToInjectedServices() {
        var progress = AppProgress()
        progress.settings.voiceEnabled = false
        progress.settings.soundEnabled = false
        progress.settings.musicEnabled = false
        let (model, _, speech, audio, _, store) = makeModel(progress: progress)

        XCTAssertFalse(model.settings.voiceEnabled)
        XCTAssertFalse(speech.enabled)
        XCTAssertFalse(audio.enabled)
        XCTAssertFalse(audio.musicEnabled)
        XCTAssertTrue(audio.calls.contains("setMusicEnabled:false"))
        // Loading a save must not write it back.
        XCTAssertEqual(store.saveCount, 0)
        XCTAssertNil(model.persistence.storageWarning)
    }

    @MainActor
    func testVoiceSettingTogglesSpeechAndStopsWhenDisabled() {
        let (model, _, speech, _, _, store) = makeModel()

        model.settings.setVoiceEnabled(false)
        XCTAssertFalse(model.settings.voiceEnabled)
        XCTAssertFalse(speech.enabled)
        XCTAssertEqual(speech.calls, ["stop"])
        XCTAssertFalse(store.stored.settings.voiceEnabled)

        model.settings.setVoiceEnabled(false)  // no-op
        XCTAssertEqual(store.saveCount, 1)

        model.settings.setVoiceEnabled(true)
        XCTAssertTrue(speech.enabled)
        XCTAssertTrue(store.stored.settings.voiceEnabled)
        XCTAssertEqual(store.saveCount, 2)
    }

    @MainActor
    func testSoundAndMusicSettingsForwardToAudio() {
        let (model, _, _, audio, _, store) = makeModel()

        model.settings.setSoundEnabled(false)
        XCTAssertFalse(audio.enabled)
        XCTAssertFalse(store.stored.settings.soundEnabled)

        model.settings.setMusicEnabled(false)
        XCTAssertFalse(audio.musicEnabled)
        XCTAssertTrue(audio.calls.contains("setMusicEnabled:false"))
        XCTAssertFalse(store.stored.settings.musicEnabled)

        model.settings.setMusicEnabled(true)
        XCTAssertTrue(audio.musicEnabled)
        XCTAssertTrue(audio.calls.contains("setMusicEnabled:true"))
        XCTAssertTrue(store.stored.settings.musicEnabled)
    }

    @MainActor
    func testSpeechActivityDucksMusicInASingleHop() {
        let (model, _, speech, audio, _, _) = makeModel()

        speech.simulateSpeechActivity(true)
        XCTAssertEqual(audio.duckedValues, [true])
        speech.simulateSpeechActivity(false)
        XCTAssertEqual(audio.duckedValues, [true, false])
        // AppModel wires the callback; the fake must still have one.
        XCTAssertNotNil(speech.onSpeechActivityChanged)
        _ = model
    }

    /// The first AVFoundation voice query can block for tens of seconds, so the
    /// model looks it up off the main thread and publishes the result (#20).
    @MainActor
    func testVoiceAvailabilityIsLookedUpAsynchronouslyForTheParentHint() async {
        let speech = FakeSpeech()
        speech.voiceAvailable = false
        let (model, _, _, _, _, _) = makeModel(speech: speech)
        XCTAssertTrue(model.settings.isVoiceAvailable, "No hint until the lookup has completed")

        await model.settings.refreshVoiceAvailability()
        XCTAssertFalse(model.settings.isVoiceAvailable)

        speech.voiceAvailable = true
        await model.settings.refreshVoiceAvailability()
        XCTAssertTrue(model.settings.isVoiceAvailable, "A newly installed voice clears the hint")
    }

    // MARK: - Rewards / persistence

    @MainActor
    func testCompleteSessionAwardsAndPersists() {
        let (model, clock, _, _, _, store) = makeModel()
        let reward = model.completeSession()

        XCTAssertEqual(reward.coinsEarned, 1)
        XCTAssertEqual(reward.newBadges, [.ersteBuerste])
        XCTAssertEqual(model.rewards.coins, 1)
        XCTAssertEqual(model.rewards.bestStreak, 1)
        XCTAssertEqual(store.stored.rewards.coins, 1)
        XCTAssertEqual(store.stored.rewards.completedSessions, 1)
        XCTAssertEqual(store.saveCount, 1)
        // The session is attributed to the wall-clock day from the clock.
        let day = DayKey(date: clock.now, calendar: TestCalendar.berlin())
        XCTAssertEqual(store.stored.rewards.lastCompletedDay, day)
    }

    @MainActor
    func testCompleteSessionUsesExplicitDate() {
        let (model, _, _, _, _, store) = makeModel()
        let otherDay = TestCalendar.date(2025, 5, 10, 9, 0)
        _ = model.completeSession(at: otherDay)
        let expected = DayKey(date: otherDay, calendar: TestCalendar.berlin())
        XCTAssertEqual(store.stored.rewards.lastCompletedDay, expected)
    }

    @MainActor
    func testSaveFailureSetsStorageWarning() {
        let store = FakeStore()
        let (model, _, _, _, _, _) = makeModel(store: store)
        store.saveError = TestError.saveFailed

        model.settings.setMode(.twoMinutes)
        XCTAssertEqual(store.saveCount, 1)
        XCTAssertNotNil(model.persistence.storageWarning)
        XCTAssertEqual(model.persistence.storageWarning, Strings.saveWarning)
        // A later failure keeps the first warning valid.
        model.settings.setMode(.threeMinutes)
        XCTAssertEqual(model.persistence.storageWarning, Strings.saveWarning)
    }

    @MainActor
    func testLoadFailureStartsFreshWithWarning() {
        let store = FakeStore()
        store.loadError = TestError.loadFailed
        let (model, _, _, _, _, _) = makeModel(store: store)

        XCTAssertEqual(store.loadCount, 1)
        XCTAssertEqual(model.rewards.state, RewardState())
        XCTAssertEqual(model.settings.mode, AppSettings().mode)
        XCTAssertFalse(model.settings.onboardingCompleted)
        XCTAssertNotNil(model.persistence.storageWarning)
        XCTAssertEqual(model.persistence.storageWarning, Strings.loadWarning)
    }

    // MARK: - Worksheet / outfit persistence

    @MainActor
    func testModeAndWorkshopChangesPersist() {
        var progress = AppProgress()
        progress.rewards.coins = 5
        progress.rewards.unlockedBadges = [.ersteBuerste, .dreiTage]
        let store = FakeStore()
        let (model, _, _, _, _, _) = makeModel(progress: progress, store: store)

        XCTAssertEqual(model.rewards.unlockedBadgeList, [.ersteBuerste, .dreiTage])

        model.settings.setMode(.twoMinutes)
        XCTAssertEqual(store.stored.settings.mode, .twoMinutes)

        let placement = model.workshop.place(.ersteBuerste, atX: 0.4, y: 0.4)
        XCTAssertNotNil(placement)
        XCTAssertEqual(model.workshop.placements.count, 1)
        XCTAssertEqual(store.stored.workshop.placements.count, 1)
        // A locked badge cannot be placed.
        XCTAssertNil(model.workshop.place(.siebenTage, atX: 0.2, y: 0.2))
        XCTAssertEqual(store.stored.workshop.placements.count, 1)

        if let placement {
            model.workshop.move(id: placement.id, toX: 0.6, y: 0.7)
            XCTAssertEqual(store.stored.workshop.placements.first?.x ?? 0, 0.6, accuracy: 0.0001)
            XCTAssertEqual(store.stored.workshop.placements.first?.y ?? 0, 0.7, accuracy: 0.0001)
            model.workshop.remove(id: placement.id)
            XCTAssertTrue(store.stored.workshop.placements.isEmpty)
        }

        XCTAssertNotNil(model.workshop.place(.ersteBuerste, atX: 0.5, y: 0.5))
        model.workshop.clear()
        XCTAssertTrue(store.stored.workshop.placements.isEmpty)
    }

    @MainActor
    func testOutfitSelectionRespectsUnlockAndPersists() {
        let lockedStore = FakeStore()
        let (lockedModel, _, _, _, _, _) = makeModel(store: lockedStore)
        XCTAssertFalse(lockedModel.wardrobe.selectHeadgear(.laurel))
        XCTAssertFalse(lockedModel.wardrobe.selectBackgear(.purpleCloak))
        XCTAssertFalse(lockedModel.wardrobe.selectExtragear(.eagleStandard))
        XCTAssertEqual(lockedStore.saveCount, 0)

        var progress = AppProgress()
        progress.rewards.completedSessions = 30
        progress.rewards.bestStreak = 14
        let store = FakeStore()
        let (model, _, _, _, _, _) = makeModel(progress: progress, store: store)

        XCTAssertTrue(model.wardrobe.selectHeadgear(.laurel))
        XCTAssertEqual(store.stored.outfit.head, .laurel)
        XCTAssertTrue(model.wardrobe.selectBackgear(.purpleCloak))
        XCTAssertEqual(store.stored.outfit.back, .purpleCloak)
        XCTAssertTrue(model.wardrobe.selectExtragear(.eagleStandard))
        XCTAssertEqual(store.stored.outfit.extra, .eagleStandard)
        let saves = store.saveCount
        // Selecting the current item again is a no-op.
        XCTAssertTrue(model.wardrobe.selectHeadgear(.laurel))
        XCTAssertEqual(store.saveCount, saves)
        XCTAssertEqual(model.wardrobe.outfit.head, .laurel)
    }

    @MainActor
    func testSanitizedOutfitHidesLockedSelection() {
        var progress = AppProgress()
        progress.outfit.head = .laurel
        progress.outfit.back = .purpleCloak
        let (model, _, _, _, _, _) = makeModel(progress: progress)
        XCTAssertEqual(model.wardrobe.outfit.head, .helmet)
        XCTAssertEqual(model.wardrobe.outfit.back, .none)
    }

    @MainActor
    func testResetProgressClearsEverything() {
        var progress = AppProgress()
        progress.rewards.coins = 9
        progress.parentGate.failedAttempts = 4
        progress.settings.mode = .twoMinutes
        let (model, _, speech, audio, _, store) = makeModel(progress: progress)

        model.resetProgress()
        XCTAssertEqual(store.resetCount, 1)
        XCTAssertEqual(model.rewards.state, RewardState())
        XCTAssertEqual(model.settings.mode, AppSettings().mode)
        XCTAssertFalse(model.settings.onboardingCompleted)
        XCTAssertNil(model.persistence.storageWarning)
        XCTAssertTrue(speech.calls.contains("stop"))
        XCTAssertTrue(audio.calls.contains("stopMarch"))
        XCTAssertTrue(store.stored.settings.musicEnabled)
    }

    // MARK: - Onboarding and re-brush reminder (#6)

    @MainActor
    func testOnboardingIsPendingOnFirstLaunchAndPersistsWhenCompleted() {
        let (model, _, _, _, _, store) = makeModel()
        XCTAssertFalse(model.settings.onboardingCompleted)

        model.settings.completeOnboarding()
        XCTAssertTrue(model.settings.onboardingCompleted)
        XCTAssertTrue(store.stored.onboardingCompleted)
        XCTAssertEqual(store.saveCount, 1)

        model.settings.completeOnboarding()
        XCTAssertEqual(store.saveCount, 1, "completing twice must not save twice")
    }

    @MainActor
    func testOnboardingCanBeReplayedFromSettings() {
        var progress = AppProgress()
        progress.onboardingCompleted = true
        let (model, _, _, _, _, store) = makeModel(progress: progress)

        model.settings.replayOnboarding()
        XCTAssertFalse(model.settings.onboardingCompleted)
        XCTAssertFalse(store.stored.onboardingCompleted)

        model.settings.replayOnboarding()
        XCTAssertEqual(store.saveCount, 1)
    }

    #if DEBUG
        @MainActor
        func testUITestFlagSkipsTheOnboardingWithoutWritingTheSave() {
            let (model, _, _, _, _, store) = makeModel(
                processInfo: StubProcessInfo(["ZP_UI_TEST_SKIP_ONBOARDING": "1"])
            )
            XCTAssertTrue(model.settings.onboardingCompleted)
            XCTAssertEqual(store.saveCount, 0)
        }
    #endif

    @MainActor
    func testRebrushReminderIsOffByDefaultAndPersists() {
        let (model, _, _, _, _, store) = makeModel()
        XCTAssertFalse(model.settings.rebrushReminder)

        model.settings.setRebrushReminder(true)
        XCTAssertTrue(model.settings.rebrushReminder)
        XCTAssertTrue(store.stored.settings.rebrushReminder)

        model.settings.setRebrushReminder(true)
        XCTAssertEqual(store.saveCount, 1)
    }

    @MainActor
    func testResetProgressShowsTheOnboardingAgain() {
        var progress = AppProgress()
        progress.onboardingCompleted = true
        let (model, _, _, _, _, _) = makeModel(progress: progress)
        model.resetProgress()
        XCTAssertFalse(model.settings.onboardingCompleted)
    }

    @MainActor
    func testPrepareAudioActivatesTheSession() {
        let (model, _, _, audio, _, _) = makeModel()
        model.audio.activateSession()
        XCTAssertTrue(audio.calls.contains("activate"))
    }

    // MARK: - Time context (#14)

    @MainActor
    func testDerivedDayStateUsesInjectedClock() {
        let (model, clock, _, _, _, _) = makeModel()
        _ = model.completeSession()
        XCTAssertEqual(model.rewards.todaySessions, 1)
        XCTAssertEqual(model.rewards.activeStreak, 1)

        // Wall clock moves to the next day; uptime is irrelevant to the day.
        clock.advanceWallClock(4 * 60 * 60)
        XCTAssertEqual(model.rewards.todaySessions, 0)
        // The streak survives because the last completed day is yesterday.
        XCTAssertEqual(model.rewards.activeStreak, 1)
    }

    @MainActor
    func testMidnightRefreshInvalidatesDerivedDayState() {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 12, 23, 59), uptime: 100)
        let (model, _, _, _, _, _) = makeModel(clock: clock)
        _ = model.completeSession()
        let before = model.dateContext.dayRevision

        clock.advanceWallClock(120)  // 2025-05-13 00:01
        XCTAssertEqual(model.dateContext.dayRevision, before)
        XCTAssertEqual(model.rewards.todaySessions, 0)
        XCTAssertEqual(model.rewards.activeStreak, 1)

        model.dateContext.refresh()
        XCTAssertEqual(model.dateContext.dayRevision, before + 1)
        XCTAssertEqual(model.rewards.todaySessions, 0)
        XCTAssertEqual(model.rewards.activeStreak, 1)
    }

    @MainActor
    func testPinnedCalendarIsKeptOnRefresh() {
        let pinned = TestCalendar.berlin()
        let (model, _, _, _, _, _) = makeModel(calendar: pinned)
        model.dateContext.refresh()
        XCTAssertEqual(model.dateContext.calendar, pinned)
    }

    @MainActor
    func testCalendarDayNotificationRefreshesDayRevision() async throws {
        let (model, _, _, _, _, _) = makeModel()
        let before = model.dateContext.dayRevision
        NotificationCenter.default.post(name: .NSCalendarDayChanged, object: nil)
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(model.dateContext.dayRevision, before + 1)
    }

    @MainActor
    func testSystemTimeZoneNotificationRefreshesDayRevision() async throws {
        let (model, _, _, _, _, _) = makeModel()
        let before = model.dateContext.dayRevision
        NotificationCenter.default.post(name: .NSSystemTimeZoneDidChange, object: nil)
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(model.dateContext.dayRevision, before + 1)
    }

    // MARK: - Parent gate (#21)

    @MainActor
    func testParentGateFailurePersistsEscalation() {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 12, 20, 0))
        let store = FakeStore()
        let (model, _, _, _, _, _) = makeModel(store: store, clock: clock)

        XCTAssertEqual(model.settings.registerParentGateFailure(), 0)
        XCTAssertEqual(model.settings.registerParentGateFailure(), 0)
        XCTAssertEqual(model.settings.parentGateRemainingLockout(), 0, accuracy: 0.001)
        XCTAssertEqual(model.settings.registerParentGateFailure(), 30, accuracy: 0.001)
        XCTAssertEqual(model.settings.parentGateRemainingLockout(), 30, accuracy: 0.001)
        XCTAssertEqual(store.stored.parentGate.failedAttempts, 3)
        XCTAssertEqual(store.saveCount, 3)

        clock.advanceWallClock(10)
        XCTAssertEqual(model.settings.parentGateRemainingLockout(), 20, accuracy: 0.001)
        clock.advanceWallClock(25)
        XCTAssertEqual(model.settings.parentGateRemainingLockout(), 0, accuracy: 0.001)

        XCTAssertEqual(model.settings.registerParentGateFailure(), 60, accuracy: 0.001)
        clock.advanceWallClock(61)
        XCTAssertEqual(model.settings.registerParentGateFailure(), 300, accuracy: 0.001)
    }

    @MainActor
    func testParentGateLockoutSurvivesRelaunch() {
        let clock = FakeClock()
        let store = FakeStore()
        let (model, _, _, _, _, _) = makeModel(store: store, clock: clock)
        for _ in 0..<3 { model.settings.registerParentGateFailure() }
        XCTAssertEqual(model.settings.parentGateRemainingLockout(), 30, accuracy: 0.001)

        // New app instance, same store (as after an app relaunch).
        let (relaunched, _, _, _, _, _) = makeModel(store: store, clock: clock, seedProgress: false)
        XCTAssertEqual(relaunched.settings.parentGateRemainingLockout(), 30, accuracy: 0.001)
        // And the question count survives: the next failure escalates.
        XCTAssertEqual(relaunched.settings.registerParentGateFailure(), 60, accuracy: 0.001)
    }

    @MainActor
    func testParentGateSuccessClearsLockout() {
        let (model, _, _, _, _, store) = makeModel()
        for _ in 0..<4 { model.settings.registerParentGateFailure() }
        XCTAssertGreaterThan(model.settings.parentGateRemainingLockout(), 0)

        model.settings.registerParentGateSuccess()
        XCTAssertEqual(model.settings.parentGateRemainingLockout(), 0)
        XCTAssertEqual(store.stored.parentGate, ParentGateGuard())
    }

    // MARK: - Session in progress (#8)

    private func makeActiveRecord(
        savedAt: Date,
        elapsed: TimeInterval = 30,
        schedule: BrushSchedule = BrushSchedule(mode: .threeMinutes, zoneDuration: 10)
    ) -> ActiveSessionRecord {
        ActiveSessionRecord(schedule: schedule, elapsed: elapsed, savedAt: savedAt)
    }

    @MainActor
    func testSetActiveSessionPersistsAndClears() {
        let (model, clock, _, _, _, store) = makeModel()
        let record = makeActiveRecord(savedAt: clock.now)

        XCTAssertNil(model.sessionRecovery.restorableSession)
        model.sessionRecovery.setActiveSession(record)
        XCTAssertEqual(model.sessionRecovery.restorableSession, record)
        XCTAssertEqual(store.stored.activeSession, record)

        model.sessionRecovery.clearActiveSession()
        XCTAssertNil(model.sessionRecovery.restorableSession)
        XCTAssertNil(store.stored.activeSession)
        let saves = store.saveCount
        model.sessionRecovery.clearActiveSession()  // no-op when already clear
        XCTAssertEqual(store.saveCount, saves)
    }

    @MainActor
    func testFreshActiveSessionIsOfferedWithoutRewritingOnLaunch() {
        let clock = FakeClock()
        let record = makeActiveRecord(savedAt: clock.now.addingTimeInterval(-300))
        var progress = AppProgress()
        progress.rewards.coins = 5
        progress.activeSession = record
        let store = FakeStore()
        let (model, _, _, _, _, _) = makeModel(progress: progress, store: store, clock: clock)

        XCTAssertEqual(model.sessionRecovery.restorableSession, record)
        XCTAssertEqual(model.rewards.coins, 5)
        XCTAssertEqual(store.saveCount, 0, "A fresh record must not be rewritten on launch")
    }

    @MainActor
    func testExpiredActiveSessionIsDiscardedOnLaunch() {
        let clock = FakeClock()
        let record = makeActiveRecord(savedAt: clock.now.addingTimeInterval(-3 * 60 * 60))
        var progress = AppProgress()
        progress.rewards.coins = 5
        progress.activeSession = record
        let store = FakeStore()
        let (model, _, _, _, _, _) = makeModel(progress: progress, store: store, clock: clock)

        XCTAssertNil(model.sessionRecovery.restorableSession)
        XCTAssertNil(model.sessionRecovery.activeSession)
        XCTAssertNil(store.stored.activeSession, "The stale record must be cleared from the store")
        XCTAssertEqual(model.rewards.coins, 5, "Other progress is kept")
        XCTAssertEqual(store.saveCount, 1)
    }

    @MainActor
    func testRestorableSessionExpiresAtRuntime() {
        let (model, clock, _, _, _, _) = makeModel()
        let record = makeActiveRecord(savedAt: clock.now)
        model.sessionRecovery.setActiveSession(record)
        XCTAssertNotNil(model.sessionRecovery.restorableSession)

        clock.advanceWallClock(ActiveSessionRecord.restoreWindow + 1)
        XCTAssertNil(model.sessionRecovery.restorableSession)
    }

    @MainActor
    func testCompleteSessionConsumesTheActiveSession() {
        let clock = FakeClock()
        let (model, _, _, _, _, store) = makeModel(clock: clock)
        model.sessionRecovery.setActiveSession(makeActiveRecord(savedAt: clock.now, elapsed: 30))

        let reward = model.completeSession(at: clock.now)
        XCTAssertEqual(reward.coinsEarned, 1)
        XCTAssertNil(store.stored.activeSession)
        XCTAssertNil(model.sessionRecovery.restorableSession)

        // Relaunching with the same store must not offer the completed session.
        let (relaunched, _, _, _, _, _) = makeModel(store: store, clock: clock, seedProgress: false)
        XCTAssertNil(relaunched.sessionRecovery.restorableSession)
    }

    @MainActor
    func testModeChangeClearsThePendingSession() {
        let (model, clock, _, _, _, store) = makeModel()
        model.sessionRecovery.setActiveSession(makeActiveRecord(savedAt: clock.now))
        model.settings.setMode(.twoMinutes)
        XCTAssertNil(store.stored.activeSession)
        XCTAssertNil(model.sessionRecovery.restorableSession)
    }

    // MARK: - Reward rules v1.9 (#2, #3, #6)

    @MainActor
    func testMorningAndEveningSlotsFollowTheInjectedClock() {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 12, 8, 0), uptime: 100)
        let (model, _, _, _, _, _) = makeModel(clock: clock)

        XCTAssertFalse(model.rewards.morningDoneToday)
        XCTAssertFalse(model.rewards.eveningDoneToday)

        _ = model.completeSession()  // 08:00 -> morning
        XCTAssertTrue(model.rewards.morningDoneToday)
        XCTAssertFalse(model.rewards.eveningDoneToday)
        XCTAssertEqual(model.rewards.todaySessions, 1)
        XCTAssertEqual(model.rewards.activeStreak, 1)

        clock.advanceWallClock(12 * 60 * 60)  // 20:00 -> evening
        let second = model.completeSession()
        XCTAssertEqual(second.dayPart, .evening)
        XCTAssertEqual(second.coinsEarned, 1)
        XCTAssertTrue(model.rewards.morningDoneToday)
        XCTAssertTrue(model.rewards.eveningDoneToday)
        XCTAssertEqual(model.rewards.todaySessions, 2)

        clock.advanceWallClock(12 * 60 * 60)  // next day 08:00
        XCTAssertFalse(model.rewards.morningDoneToday)
        XCTAssertFalse(model.rewards.eveningDoneToday)
        XCTAssertEqual(model.rewards.todaySessions, 0)
        // Two sessions on the same day leave the streak at 1; it stays
        // visible until the next day is completed.
        XCTAssertEqual(model.rewards.activeStreak, 1)
        XCTAssertEqual(model.completeSession().currentStreak, 2)
    }

    @MainActor
    func testThirdSessionOfTheDayIsCapped() {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 12, 10, 0), uptime: 100)
        let (model, _, _, _, _, store) = makeModel(clock: clock)

        let first = model.completeSession()
        let second = model.completeSession()
        let third = model.completeSession()

        XCTAssertEqual(first.coinsEarned, 1)
        XCTAssertEqual(second.coinsEarned, 1)
        XCTAssertTrue(third.isRewardCapped)
        XCTAssertEqual(third.coinsEarned, 0)
        XCTAssertEqual(third.totalCoins, 2)
        XCTAssertEqual(model.rewards.coins, 2)
        XCTAssertEqual(model.rewards.todaySessions, 2)
        XCTAssertEqual(store.stored.rewards.completedSessions, 2)
        XCTAssertEqual(store.stored.rewards.coins, 2)
        let today = DayKey(date: clock.now, calendar: TestCalendar.berlin())
        XCTAssertEqual(store.stored.rewards.sessionsByDay[today], 2)
        // Capped sessions never leave a restorable session behind either.
        XCTAssertNil(model.sessionRecovery.restorableSession)
    }

    @MainActor
    func testWeeklyFreezeAndStreakResetFlowThroughAppModel() {
        let clock = FakeClock(now: TestCalendar.date(2025, 5, 5, 8, 0), uptime: 100)
        let (model, _, _, _, _, _) = makeModel(clock: clock)

        _ = model.completeSession()  // Mon May 5
        clock.advanceWallClock(24 * 60 * 60)
        _ = model.completeSession()  // Tue May 6
        clock.advanceWallClock(2 * 24 * 60 * 60)  // Thu May 8, May 7 missed
        let forgiven = model.completeSession()
        XCTAssertTrue(forgiven.isStreakForgiven)
        XCTAssertEqual(forgiven.currentStreak, 3)
        XCTAssertEqual(model.rewards.activeStreak, 3)
        XCTAssertEqual(model.rewards.bestStreak, 3)

        // Two more days missed -> the next completion restarts the streak.
        clock.advanceWallClock(4 * 24 * 60 * 60)  // Mon May 12
        let reset = model.completeSession()
        XCTAssertTrue(reset.streakWasReset)
        XCTAssertFalse(reset.isStreakForgiven)
        XCTAssertEqual(reset.currentStreak, 1)
        XCTAssertEqual(reset.bestStreak, 3)
        XCTAssertEqual(model.rewards.activeStreak, 1)
        XCTAssertEqual(model.rewards.bestStreak, 3)
    }

    // MARK: - UI-test fast mode (#20)

    @MainActor
    func testCelebrationDelayIsThreeSecondsAndMotionIsNotForcedByDefault() {
        let (model, _, _, _, _, _) = makeModel()
        XCTAssertEqual(model.celebrationDelay, 3, accuracy: 0.0001)
        XCTAssertEqual(AppModel.celebrationDelay, 3, accuracy: 0.0001)
        XCTAssertFalse(model.forcesReducedMotion)
    }

    #if DEBUG
        @MainActor
        func testFastModeShortensCelebrationAndForcesReducedMotion() {
            let model = AppModel(
                store: FakeStore(),
                calendar: TestCalendar.berlin(),
                clock: FakeClock(),
                processInfo: StubProcessInfo(["ZP_UI_TEST_FAST": "1"]),
                speech: FakeSpeech(),
                audio: FakeAudio(),
                haptics: FakeHaptics()
            )
            XCTAssertEqual(model.celebrationDelay, 0.25, accuracy: 0.0001)
            XCTAssertTrue(model.forcesReducedMotion)
        }
    #endif
}

extension AppModel {
    @discardableResult
    fileprivate func completeSession(at date: Date) -> CompletionReward {
        rewards.completeSession(at: date)
    }

    @discardableResult
    fileprivate func completeSession() -> CompletionReward {
        rewards.completeSession(at: clock.now)
    }
}
