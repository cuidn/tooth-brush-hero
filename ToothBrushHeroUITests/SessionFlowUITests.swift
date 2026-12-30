import XCTest

/// Session lifecycle: complete, pause/quit, background, relaunch-resume, daily cap and
/// the normal-animation smoke test.
final class SessionFlowUITests: UITestCase {

    /// streak and today's session. Then the reward screen shows the sticker.
    @MainActor
    func testCompleteSessionAwardsCoinStreakAndSticker() throws {
        let app = launchApp(reset: true)

        // Home screen starts at zero.
        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 15), "Home screen should appear")
        waitForLabel(app.staticTexts["coinTotal"], toEqual: "0")
        waitForLabel(app.staticTexts["streakTotal"], toEqual: "0")

        // Start the shortened 6 x 1 s session.
        startButton.tap()

        // The session screen appears with the timer and the pause button.
        // (Do not assert the first zone name: in the accelerated test the
        // zone may already have advanced while XCTest takes its snapshot.)
        XCTAssertTrue(app.buttons["pauseButton"].appears(timeout: 15), "Session screen should appear")
        // The ring + countdown + zone + gate progress are one VoiceOver
        // element ("timerRing") whose value contains the visible state (#9).
        let timerRing = app.descendants(matching: .any)["timerRing"]
        XCTAssertTrue(timerRing.appears(timeout: 5), "Timer should be visible")
        let timerValue = timerRing.value as? String ?? ""
        XCTAssertTrue(
            timerValue.contains("Tor"),
            "Timer accessibility value should include the gate progress, got: \(timerValue)"
        )

        // Celebration appears once the session finishes.
        let celebrationTitle = app.staticTexts["celebrationTitle"]
        XCTAssertTrue(celebrationTitle.appears(timeout: 20), "Celebration should appear")
        waitForLabel(celebrationTitle, toEqual: "Super gemacht!")
        waitForLabel(app.staticTexts["triumphText"], toEqual: "Triumph! Rom ist gerettet!")
        waitForLabel(app.staticTexts["celebrationCoins"], toEqual: "+1 Münze")
        waitForLabel(app.staticTexts["newBadgeLabel"], toEqual: "Legionär")

        // "Weiter" only appears after the celebration delay (0.25 s in fast mode).
        let continueButton = app.buttons["continueButton"]
        XCTAssertTrue(continueButton.appears(timeout: 10), "Continue button should appear")
        waitForHittable(continueButton)
        continueButton.tap()

        // Back on the home screen with updated stats.
        XCTAssertTrue(startButton.appears(timeout: 10), "Should return to the home screen")
        waitForHittable(startButton)
        waitForLabel(app.staticTexts["coinTotal"], toEqual: "1")
        waitForLabel(app.staticTexts["streakTotal"], toEqual: "1")
        waitForLabel(app.staticTexts["todayStatus"], toEqual: "Heute schon 1× geputzt")

        // Rewards screen shows the unlocked sticker and the coin balance.
        let rewardsButton = app.buttons["rewardsButton"]
        XCTAssertTrue(rewardsButton.appears(timeout: 5))
        waitForHittable(rewardsButton)
        rewardsButton.tap()

        XCTAssertTrue(app.staticTexts["Legionär"].appears(timeout: 10))
        waitForLabel(app.staticTexts["rewardsCoinTotal"], toEqual: "1")
        XCTAssertTrue(app.staticTexts["Gladiator"].exists, "Locked stickers are still listed")

        // Mosaic workshop: place an unlocked sticker and verify it persists.
        let workshopButton = app.buttons["workshopButton"]
        XCTAssertTrue(workshopButton.appears(timeout: 5), "Workshop entry should exist")
        waitForHittable(workshopButton)
        workshopButton.tap()

        let trayBadge = app.buttons["tray-badge-ersteBuerste"]
        XCTAssertTrue(trayBadge.appears(timeout: 10), "Unlocked sticker should be offered")
        waitForLabel(app.staticTexts["workshopCount"], toEqual: "0 Sticker auf dem Mosaik")
        waitForHittable(trayBadge)
        trayBadge.tap()
        waitForLabel(app.staticTexts["workshopCount"], toEqual: "1 Sticker auf dem Mosaik")

        // Relaunch without reset: the placed sticker must still be there.
        app.terminate()
        let relaunched = launchApp(reset: false)
        XCTAssertTrue(relaunched.buttons["startButton"].appears(timeout: 15))
        relaunched.buttons["rewardsButton"].tap()
        let workshopButton2 = relaunched.buttons["workshopButton"]
        XCTAssertTrue(workshopButton2.appears(timeout: 10))
        workshopButton2.tap()
        waitForLabel(relaunched.staticTexts["workshopCount"], toEqual: "1 Sticker auf dem Mosaik")
    }

    /// overlay and "Weiterputzen" resumes it (issue #1).
    @MainActor
    func testBackgroundingPausesSession() throws {
        let app = launchApp(reset: true, zoneSeconds: "10")

        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 15))
        startButton.tap()
        XCTAssertTrue(app.buttons["pauseButton"].appears(timeout: 15))

        // Leaving the app (Home screen) must pause the session.
        sendToBackground(app)
        app.activate()

        let resumeButton = app.buttons["resumeButton"]
        XCTAssertTrue(
            resumeButton.appears(timeout: 10),
            "Backgrounding the app should pause the session"
        )
        resumeButton.tap()
        XCTAssertTrue(
            app.buttons["pauseButton"].appears(timeout: 15),
            "Weiterputzen should resume the session"
        )
        app.terminate()
    }

    /// Pause -> quit -> confirmation: back on Home, no reward is awarded.
    @MainActor
    func testPauseThenQuitReturnsHomeWithoutReward() throws {
        let app = launchApp(reset: true, zoneSeconds: "10")

        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 15))
        startButton.tap()

        let pauseButton = app.buttons["pauseButton"]
        XCTAssertTrue(pauseButton.appears(timeout: 15))
        pauseButton.tap()

        let quitButton = app.buttons["quitButton"]
        XCTAssertTrue(quitButton.appears(timeout: 5))
        quitButton.tap()

        let confirm = app.buttons["Zähneputzen beenden"]
        XCTAssertTrue(confirm.appears(timeout: 5), "Quit confirmation should appear")
        confirm.tap()

        XCTAssertTrue(startButton.appears(timeout: 10), "Quitting should return to Home")
        waitForLabel(app.staticTexts["coinTotal"], toEqual: "0")
        waitForLabel(app.staticTexts["streakTotal"], toEqual: "0")
        app.terminate()
    }

    /// background is offered as "Weiterputzen?" and continues paused.
    @MainActor
    func testRelaunchOffersResumeAndContinuesSession() throws {
        let app = launchApp(reset: true, zoneSeconds: "10")

        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 15))
        startButton.tap()
        XCTAssertTrue(app.buttons["pauseButton"].appears(timeout: 15))

        // A record is only restorable once some brushing time has elapsed
        // (ActiveSessionRecord.isRestorable needs elapsed > 0), so wait until
        // the countdown has visibly advanced.
        let timerRing = app.descendants(matching: .any)["timerRing"]
        XCTAssertTrue(timerRing.appears(timeout: 15))
        let initialTimer = timerRing.value as? String
        let deadline = Date().addingTimeInterval(15)
        while (timerRing.value as? String) == initialTimer && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertNotEqual(timerRing.value as? String, initialTimer, "The countdown should advance")

        // Leave the app. The background handler pauses the session and saves
        // the record synchronously (SessionOrchestrator.pause, then
        // UserDefaultsProgressStore.save). Coming back and seeing the pause
        // overlay proves that handler has finished, so terminating now cannot
        // race the save (a fixed sleep used to guard this).
        sendToBackground(app)
        app.activate()
        XCTAssertTrue(
            app.buttons["resumeButton"].appears(timeout: 15),
            "Backgrounding should pause and save the session"
        )
        app.terminate()

        let relaunched = launchApp(reset: false, zoneSeconds: "10")
        let resumeOffer = relaunched.buttons["resumeSessionButton"]
        XCTAssertTrue(
            resumeOffer.appears(timeout: 15),
            "A saved session should offer 'Weiterputzen?' after relaunch"
        )
        waitForHittable(resumeOffer)
        resumeOffer.tap()

        // A restored session starts paused; the child confirms to continue.
        let resumeButton = relaunched.buttons["resumeButton"]
        XCTAssertTrue(
            resumeButton.appears(timeout: 10),
            "The restored session should wait on the pause overlay"
        )
        waitForHittable(resumeButton)
        resumeButton.tap()
        XCTAssertTrue(
            relaunched.buttons["pauseButton"].appears(timeout: 15),
            "Weiterputzen should continue the restored session"
        )
        relaunched.terminate()
    }

    /// the third one is celebrated without a coin and explains why.
    @MainActor
    func testThirdSessionIsCappedAndExplained() throws {
        let app = launchApp(reset: true, zoneSeconds: "0.3")
        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 15))

        // Morning/evening slot pills exist on Home (#3).
        XCTAssertTrue(app.descendants(matching: .any)["morningSlot"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["eveningSlot"].exists)

        // First session: +1 coin.
        startButton.tap()
        let celebrationTitle = app.staticTexts["celebrationTitle"]
        XCTAssertTrue(celebrationTitle.appears(timeout: 20))
        waitForLabel(app.staticTexts["celebrationCoins"], toEqual: "+1 Münze")
        let continueButton = app.buttons["continueButton"]
        XCTAssertTrue(continueButton.appears(timeout: 10))
        continueButton.tap()
        XCTAssertTrue(startButton.appears(timeout: 10))

        // Second session: still +1 coin.
        startButton.tap()
        XCTAssertTrue(celebrationTitle.appears(timeout: 20))
        waitForLabel(app.staticTexts["celebrationCoins"], toEqual: "+1 Münze")
        XCTAssertTrue(continueButton.appears(timeout: 10))
        continueButton.tap()
        XCTAssertTrue(startButton.appears(timeout: 10))

        // Third session: capped, no coin pill, friendly explanation instead.
        startButton.tap()
        XCTAssertTrue(celebrationTitle.appears(timeout: 20))
        let capped = app.staticTexts["rewardCappedMessage"]
        XCTAssertTrue(capped.appears(timeout: 5), "The third session should explain the daily cap")
        waitForLabel(capped, toEqual: "Heute bist du schon Held genug!")
        XCTAssertFalse(
            app.staticTexts["celebrationCoins"].exists,
            "A capped session must not show a coin reward"
        )
        XCTAssertTrue(continueButton.appears(timeout: 10))
        continueButton.tap()

        XCTAssertTrue(startButton.appears(timeout: 10))
        waitForLabel(app.staticTexts["coinTotal"], toEqual: "2")
        waitForLabel(app.staticTexts["todayStatus"], toEqual: "Heute schon 2× geputzt")
        app.terminate()
    }

    /// to Home. Every other UI test runs in fast mode.
    @MainActor
    func testNormalAnimationsSmoke() throws {
        let app = launchApp(reset: true, zoneSeconds: "0.3", fast: false)
        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 15))
        startButton.tap()

        XCTAssertTrue(
            app.staticTexts["celebrationTitle"].appears(timeout: 30),
            "Celebration should appear with real animations"
        )
        let continueButton = app.buttons["continueButton"]
        XCTAssertTrue(
            continueButton.appears(timeout: 15),
            "Continue should appear after the full celebration delay"
        )
        waitForHittable(continueButton)
        continueButton.tap()

        XCTAssertTrue(startButton.appears(timeout: 15), "Should return to the home screen")
        waitForLabel(app.staticTexts["coinTotal"], toEqual: "1", timeout: 15)
        app.terminate()
    }

    /// The in-session mosaic names the active picture and moves on to the next piece
    /// when a gate is liberated (#39).
    @MainActor
    func testMosaicNamesTheActivePieceAndMovesOnPerGate() throws {
        let app = launchApp(reset: true, zoneSeconds: "6")
        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 15))
        startButton.tap()

        let mosaic = app.descendants(matching: .any)["mosaicFrieze"]
        XCTAssertTrue(mosaic.appears(timeout: 15), "The session should show the mosaic")
        waitForLabel(mosaic, toEqual: "Dein Mosaik: 0 von 6 Teilen fertig", timeout: 5)
        XCTAssertTrue(
            (mosaic.value as? String ?? "").hasPrefix("Lorbeerkranz"),
            "The first piece is the laurel wreath, got \(String(describing: mosaic.value))"
        )

        waitForLabel(mosaic, toEqual: "Dein Mosaik: 1 von 6 Teilen fertig", timeout: 15)
        XCTAssertTrue(
            (mosaic.value as? String ?? "").hasPrefix("Legionärshelm"),
            "The second piece is the helmet, got \(String(describing: mosaic.value))"
        )
    }
}
