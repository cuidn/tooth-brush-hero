import XCTest

/// UI smoke tests. They launch the app with a shortened schedule
/// (1.5 s per zone) so a complete session takes only 9 seconds while the
/// session screen is still observable by XCTest.
final class ToothBrushHeroUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    private func launchApp(
        reset: Bool,
        zoneSeconds: String = "1.5",
        contentSizeCategory: String? = nil,
        language: String = "de"
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["ZP_UI_TEST_ZONE_SECONDS"] = zoneSeconds
        if reset {
            app.launchEnvironment["ZP_UI_TEST_RESET"] = "1"
        }
        // Existing UI tests assert the German copy; pin the app language so
        // they stay deterministic on English CI simulators. New localization
        // smoke tests override this with en / zh-Hans.
        app.launchArguments += [
            "-AppleLanguages", "(\(language))",
            "-AppleLocale", localeIdentifier(for: language),
        ]
        if let contentSizeCategory {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", contentSizeCategory]
        }
        app.launch()
        return app
    }

    private func localeIdentifier(for language: String) -> String {
        switch language {
        case "de": "de_DE"
        case "zh-Hans": "zh_CN"
        default: "en_US"
        }
    }

    private func waitForLabel(_ element: XCUIElement, toEqual expected: String, timeout: TimeInterval = 10) {
        let predicate = NSPredicate(format: "label == %@", expected)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        let result = XCTWaiter.wait(for: [expectation], timeout: timeout)
        XCTAssertEqual(result, .completed, "Expected label '\(expected)', got '\(element.label)'")
    }

    /// Polls until the element exists and is hittable. UI transitions (e.g.
    /// dismissing a full-screen cover) can briefly leave elements in the
    /// hierarchy before they accept taps; waiting avoids flaky AX scroll errors.
    private func waitForHittable(
        _ element: XCUIElement,
        timeout: TimeInterval = 15,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && element.isHittable { return }
            Thread.sleep(forTimeInterval: 0.2)
        }
        XCTAssertTrue(
            element.exists && element.isHittable,
            "Element should be hittable: \(element)",
            file: file,
            line: line
        )
    }

    // MARK: - Tests

    /// Home -> short session -> celebration -> reward -> home reflects coin,
    /// streak and today's session. Then the reward screen shows the sticker.
    @MainActor
    func testCompleteSessionAwardsCoinStreakAndSticker() throws {
        let app = launchApp(reset: true)

        // Home screen starts at zero.
        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 15), "Home screen should appear")
        waitForLabel(app.staticTexts["coinTotal"], toEqual: "0")
        waitForLabel(app.staticTexts["streakTotal"], toEqual: "0")

        // Start the shortened 6 x 1.5 s session.
        startButton.tap()

        // The session screen appears with the timer and the pause button.
        // (Do not assert the first zone name: in the accelerated test the
        // zone may already have advanced while XCTest takes its snapshot.)
        XCTAssertTrue(app.buttons["pauseButton"].waitForExistence(timeout: 5), "Session screen should appear")
        // The ring + countdown + zone + gate progress are one VoiceOver
        // element ("timerRing") whose value contains the visible state (#9).
        let timerRing = app.descendants(matching: .any)["timerRing"]
        XCTAssertTrue(timerRing.waitForExistence(timeout: 5), "Timer should be visible")
        let timerValue = timerRing.value as? String ?? ""
        XCTAssertTrue(
            timerValue.contains("Tor"),
            "Timer accessibility value should include the gate progress, got: \(timerValue)"
        )

        // Celebration appears once the session finishes.
        let celebrationTitle = app.staticTexts["celebrationTitle"]
        XCTAssertTrue(celebrationTitle.waitForExistence(timeout: 20), "Celebration should appear")
        waitForLabel(celebrationTitle, toEqual: "Super gemacht!")
        waitForLabel(app.staticTexts["triumphText"], toEqual: "Triumph! Rom ist gerettet!")
        waitForLabel(app.staticTexts["celebrationCoins"], toEqual: "+1 Münze")
        waitForLabel(app.staticTexts["newBadgeLabel"], toEqual: "Legionär")

        // "Weiter" only appears after the ~3 s animation.
        let continueButton = app.buttons["continueButton"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 10), "Continue button should appear")
        waitForHittable(continueButton)
        continueButton.tap()

        // Back on the home screen with updated stats.
        XCTAssertTrue(startButton.waitForExistence(timeout: 10), "Should return to the home screen")
        waitForHittable(startButton)
        waitForLabel(app.staticTexts["coinTotal"], toEqual: "1")
        waitForLabel(app.staticTexts["streakTotal"], toEqual: "1")
        waitForLabel(app.staticTexts["todayStatus"], toEqual: "Heute schon 1× geputzt")

        // Rewards screen shows the unlocked sticker and the coin balance.
        let rewardsButton = app.buttons["rewardsButton"]
        XCTAssertTrue(rewardsButton.waitForExistence(timeout: 5))
        waitForHittable(rewardsButton)
        rewardsButton.tap()

        XCTAssertTrue(app.staticTexts["Legionär"].waitForExistence(timeout: 10))
        waitForLabel(app.staticTexts["rewardsCoinTotal"], toEqual: "1")
        XCTAssertTrue(app.staticTexts["Gladiator"].exists, "Locked stickers are still listed")

        // Mosaic workshop: place an unlocked sticker and verify it persists.
        let workshopButton = app.buttons["workshopButton"]
        XCTAssertTrue(workshopButton.waitForExistence(timeout: 5), "Workshop entry should exist")
        waitForHittable(workshopButton)
        workshopButton.tap()

        let trayBadge = app.buttons["tray-badge-ersteBuerste"]
        XCTAssertTrue(trayBadge.waitForExistence(timeout: 10), "Unlocked sticker should be offered")
        waitForLabel(app.staticTexts["workshopCount"], toEqual: "0 Sticker auf dem Mosaik")
        waitForHittable(trayBadge)
        trayBadge.tap()
        waitForLabel(app.staticTexts["workshopCount"], toEqual: "1 Sticker auf dem Mosaik")

        // Relaunch without reset: the placed sticker must still be there.
        app.terminate()
        let relaunched = launchApp(reset: false)
        XCTAssertTrue(relaunched.buttons["startButton"].waitForExistence(timeout: 15))
        relaunched.buttons["rewardsButton"].tap()
        let workshopButton2 = relaunched.buttons["workshopButton"]
        XCTAssertTrue(workshopButton2.waitForExistence(timeout: 10))
        workshopButton2.tap()
        waitForLabel(relaunched.staticTexts["workshopCount"], toEqual: "1 Sticker auf dem Mosaik")
    }

    /// Wardrobe: choose a different headgear, verify the preview label,
    /// confirm a locked item cannot be equipped and that the choice
    /// survives a relaunch.
    @MainActor
    func testWardrobeSelectionPersists() throws {
        let app = launchApp(reset: true)

        let wardrobeButton = app.buttons["wardrobeButton"]
        XCTAssertTrue(wardrobeButton.waitForExistence(timeout: 15), "Home should offer the wardrobe")
        wardrobeButton.tap()

        let selection = app.staticTexts["wardrobeSelection"]
        XCTAssertTrue(selection.waitForExistence(timeout: 10), "Wardrobe preview should appear")
        waitForLabel(selection, toEqual: "Legionärshelm · Ohne Umhang · Nichts dabei")

        // Locked item: present but disabled, and tapping it changes nothing.
        let locked = app.buttons["wardrobeItem-head-laurel"]
        XCTAssertTrue(locked.exists, "Locked items are still listed with their unlock hint")
        XCTAssertFalse(locked.isEnabled, "Locked items must not be selectable")

        // Equip the bare head ("Ohne Kopfschmuck").
        let noneHead = app.buttons["wardrobeItem-head-none"]
        XCTAssertTrue(noneHead.waitForExistence(timeout: 5))
        XCTAssertTrue(noneHead.isEnabled)
        noneHead.tap()
        waitForLabel(selection, toEqual: "Ohne Kopfschmuck · Ohne Umhang · Nichts dabei")

        // Relaunch without reset: the selection must be kept.
        app.terminate()
        let relaunched = launchApp(reset: false)
        let relaunchedWardrobe = relaunched.buttons["wardrobeButton"]
        XCTAssertTrue(relaunchedWardrobe.waitForExistence(timeout: 15))
        relaunchedWardrobe.tap()
        let relaunchedSelection = relaunched.staticTexts["wardrobeSelection"]
        XCTAssertTrue(relaunchedSelection.waitForExistence(timeout: 10))
        waitForLabel(relaunchedSelection, toEqual: "Ohne Kopfschmuck · Ohne Umhang · Nichts dabei")
    }

    /// Backgrounding the app pauses the session; returning shows the pause
    /// overlay and "Weiterputzen" resumes it (issue #1).
    @MainActor
    func testBackgroundingPausesSession() throws {
        let app = launchApp(reset: true, zoneSeconds: "10")

        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 15))
        startButton.tap()
        XCTAssertTrue(app.buttons["pauseButton"].waitForExistence(timeout: 5))

        // Leaving the app (Home screen) must pause the session.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1.0)
        app.activate()

        let resumeButton = app.buttons["resumeButton"]
        XCTAssertTrue(
            resumeButton.waitForExistence(timeout: 10),
            "Backgrounding the app should pause the session"
        )
        resumeButton.tap()
        XCTAssertTrue(
            app.buttons["pauseButton"].waitForExistence(timeout: 5),
            "Weiterputzen should resume the session"
        )
        app.terminate()
    }

    /// Parents -> math gate -> settings -> choose 2 minutes -> relaunch and
    /// verify the mode persisted and the subtitle updated.
    @MainActor
    func testParentGateOpensSettingsAndModePersists() throws {
        let app = launchApp(reset: true)

        let parentsButton = app.buttons["parentsButton"]
        XCTAssertTrue(parentsButton.waitForExistence(timeout: 15))
        parentsButton.tap()

        // Parent gate.
        let question = app.staticTexts["parentGateQuestion"]
        XCTAssertTrue(question.waitForExistence(timeout: 10), "Parent gate should appear")
        let questionText = question.label
        let numbers =
            questionText
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }
        XCTAssertEqual(numbers.count, 2, "Question should contain two numbers: \(questionText)")
        let answer = numbers[0] * numbers[1]

        let field = app.textFields["parentGateField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("\(answer)")

        let submit = app.buttons["parentGateSubmit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        submit.tap()

        // Settings screen.
        XCTAssertTrue(app.staticTexts["Putzdauer"].waitForExistence(timeout: 10), "Settings should open")
        XCTAssertTrue(app.staticTexts["Sprachführung"].exists)
        XCTAssertTrue(app.staticTexts["Töne"].exists)
        XCTAssertTrue(app.staticTexts["Musik"].exists)

        // Switch to 2 minutes.
        let twoMinutes = app.segmentedControls.buttons["2 Minuten"]
        XCTAssertTrue(twoMinutes.waitForExistence(timeout: 5), "Mode picker should offer 2 Minuten")
        twoMinutes.tap()

        // Turn the sound off to check settings persistence too.
        let soundToggle = app.switches["soundToggle"]
        XCTAssertTrue(soundToggle.waitForExistence(timeout: 5))
        soundToggle.tap()

        // Turn the Roman march off as well (v1.5).
        let musicToggle = app.switches["musicToggle"]
        XCTAssertTrue(musicToggle.waitForExistence(timeout: 5))
        if !musicToggle.isHittable {
            app.swipeUp()
        }
        musicToggle.tap()

        // Relaunch WITHOUT reset to verify persistence.
        app.terminate()
        let relaunched = launchApp(reset: false)

        let startButton = relaunched.buttons["startButton"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 15))
        // The subtitle inside the start button should now say 2 minutes.
        let buttonLabel = startButton.label
        XCTAssertTrue(
            buttonLabel.contains("2 Minuten"),
            "Start button should show the 2-minute mode, got: \(buttonLabel)"
        )

        // Sound toggle stays off.
        relaunched.buttons["parentsButton"].tap()
        let question2 = relaunched.staticTexts["parentGateQuestion"]
        XCTAssertTrue(question2.waitForExistence(timeout: 10))
        let nums = question2.label
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }
        XCTAssertEqual(nums.count, 2)
        let field2 = relaunched.textFields["parentGateField"]
        field2.tap()
        field2.typeText("\(nums[0] * nums[1])")
        relaunched.buttons["parentGateSubmit"].tap()
        XCTAssertTrue(relaunched.staticTexts["Putzdauer"].waitForExistence(timeout: 10))

        let toggles = relaunched.switches
        XCTAssertTrue(toggles["voiceToggle"].exists)
        XCTAssertTrue(toggles["soundToggle"].exists)
        let soundValue = toggles["soundToggle"].value as? String
        XCTAssertEqual(soundValue, "0", "Sound toggle should remain off after relaunch")
        XCTAssertTrue(toggles["musicToggle"].exists)
        let musicValue = toggles["musicToggle"].value as? String
        XCTAssertEqual(musicValue, "0", "Music toggle should remain off after relaunch")
    }

    /// Parent gate (#21): three wrong answers lock the gate, show the
    /// countdown message, keep the same question and disable the input.
    @MainActor
    func testParentGateLocksAfterThreeWrongAnswers() throws {
        let app = launchApp(reset: true)

        let parentsButton = app.buttons["parentsButton"]
        XCTAssertTrue(parentsButton.waitForExistence(timeout: 15))
        parentsButton.tap()

        let question = app.staticTexts["parentGateQuestion"]
        XCTAssertTrue(question.waitForExistence(timeout: 10), "Parent gate should appear")
        let questionText = question.label
        let numbers =
            questionText
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }
        XCTAssertEqual(numbers.count, 2, "Question should contain two numbers: \(questionText)")
        let wrongAnswer = numbers[0] * numbers[1] + 1

        let field = app.textFields["parentGateField"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        let submit = app.buttons["parentGateSubmit"]
        XCTAssertTrue(submit.waitForExistence(timeout: 5))

        for attempt in 1...3 {
            field.tap()
            field.typeText("\(wrongAnswer)")
            submit.tap()
            if attempt < 3 {
                XCTAssertTrue(
                    app.staticTexts["parentGateError"].waitForExistence(timeout: 5),
                    "A wrong answer should show neutral feedback"
                )
                XCTAssertEqual(question.label, questionText, "The question must not be regenerated")
                XCTAssertTrue(submit.isEnabled, "The gate should still accept attempts before the lock")
            }
        }

        let locked = app.staticTexts["parentGateLocked"]
        XCTAssertTrue(locked.waitForExistence(timeout: 5), "Three wrong answers should lock the gate")
        XCTAssertTrue(locked.label.contains("Zu viele Versuche"), "Unexpected lock text: \(locked.label)")
        XCTAssertFalse(field.isEnabled, "The answer field must be disabled during lockout")
        XCTAssertFalse(submit.isEnabled, "Submit must be disabled during lockout")
        XCTAssertEqual(question.label, questionText, "The question must stay the same during the lockout")
        app.terminate()
    }

    /// Pause -> quit -> confirmation: back on Home, no reward is awarded.
    @MainActor
    func testPauseThenQuitReturnsHomeWithoutReward() throws {
        let app = launchApp(reset: true, zoneSeconds: "10")

        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 15))
        startButton.tap()

        let pauseButton = app.buttons["pauseButton"]
        XCTAssertTrue(pauseButton.waitForExistence(timeout: 5))
        pauseButton.tap()

        let quitButton = app.buttons["quitButton"]
        XCTAssertTrue(quitButton.waitForExistence(timeout: 5))
        quitButton.tap()

        let confirm = app.buttons["Zähneputzen beenden"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5), "Quit confirmation should appear")
        confirm.tap()

        XCTAssertTrue(startButton.waitForExistence(timeout: 10), "Quitting should return to Home")
        waitForLabel(app.staticTexts["coinTotal"], toEqual: "0")
        waitForLabel(app.staticTexts["streakTotal"], toEqual: "0")
        app.terminate()
    }

    /// Relaunch-resume (#8): a session saved when the app went to the
    /// background is offered as "Weiterputzen?" and continues paused.
    @MainActor
    func testRelaunchOffersResumeAndContinuesSession() throws {
        let app = launchApp(reset: true, zoneSeconds: "10")

        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 15))
        startButton.tap()
        XCTAssertTrue(app.buttons["pauseButton"].waitForExistence(timeout: 5))

        // Let some brushing time elapse so the saved record has elapsed > 0,
        // then leave the app (saves the record) and terminate it.
        Thread.sleep(forTimeInterval: 1.5)
        XCUIDevice.shared.press(.home)
        // Give the app time to handle the background transition and flush
        // the saved session before terminating it.
        Thread.sleep(forTimeInterval: 2.0)
        app.terminate()

        let relaunched = launchApp(reset: false, zoneSeconds: "10")
        let resumeOffer = relaunched.buttons["resumeSessionButton"]
        XCTAssertTrue(
            resumeOffer.waitForExistence(timeout: 15),
            "A saved session should offer 'Weiterputzen?' after relaunch"
        )
        waitForHittable(resumeOffer)
        resumeOffer.tap()

        // A restored session starts paused; the child confirms to continue.
        let resumeButton = relaunched.buttons["resumeButton"]
        XCTAssertTrue(
            resumeButton.waitForExistence(timeout: 10),
            "The restored session should wait on the pause overlay"
        )
        waitForHittable(resumeButton)
        resumeButton.tap()
        XCTAssertTrue(
            relaunched.buttons["pauseButton"].waitForExistence(timeout: 5),
            "Weiterputzen should continue the restored session"
        )
        relaunched.terminate()
    }

    /// Accessibility size smoke (#9): the app launches and the parent gate
    /// controls remain reachable at an accessibility Dynamic Type size.
    @MainActor
    func testAccessibilityTextSizeKeepsControlsReachable() throws {
        let app = launchApp(
            reset: true,
            zoneSeconds: "10",
            contentSizeCategory: "UICTContentSizeCategoryAccessibilityL"
        )

        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 15))
        XCTAssertTrue(startButton.isHittable, "Start button should stay reachable at AX text sizes")

        let parentsButton = app.buttons["parentsButton"]
        XCTAssertTrue(parentsButton.waitForExistence(timeout: 5))
        parentsButton.tap()

        let question = app.staticTexts["parentGateQuestion"]
        XCTAssertTrue(question.waitForExistence(timeout: 10), "Parent gate should appear at AX text sizes")
        let field = app.textFields["parentGateField"]
        let submit = app.buttons["parentGateSubmit"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(submit.waitForExistence(timeout: 5))
        XCTAssertTrue(field.isEnabled, "The answer field should stay usable at AX text sizes")
        app.terminate()
    }

    /// Daily reward cap (#2): the first two sessions of a day award a coin,
    /// the third one is celebrated without a coin and explains why.
    @MainActor
    func testThirdSessionIsCappedAndExplained() throws {
        let app = launchApp(reset: true, zoneSeconds: "0.3")
        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.waitForExistence(timeout: 15))

        // Morning/evening slot pills exist on Home (#3).
        XCTAssertTrue(app.descendants(matching: .any)["morningSlot"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["eveningSlot"].exists)

        // First session: +1 coin.
        startButton.tap()
        let celebrationTitle = app.staticTexts["celebrationTitle"]
        XCTAssertTrue(celebrationTitle.waitForExistence(timeout: 20))
        waitForLabel(app.staticTexts["celebrationCoins"], toEqual: "+1 Münze")
        let continueButton = app.buttons["continueButton"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 10))
        continueButton.tap()
        XCTAssertTrue(startButton.waitForExistence(timeout: 10))

        // Second session: still +1 coin.
        startButton.tap()
        XCTAssertTrue(celebrationTitle.waitForExistence(timeout: 20))
        waitForLabel(app.staticTexts["celebrationCoins"], toEqual: "+1 Münze")
        XCTAssertTrue(continueButton.waitForExistence(timeout: 10))
        continueButton.tap()
        XCTAssertTrue(startButton.waitForExistence(timeout: 10))

        // Third session: capped, no coin pill, friendly explanation instead.
        startButton.tap()
        XCTAssertTrue(celebrationTitle.waitForExistence(timeout: 20))
        let capped = app.staticTexts["rewardCappedMessage"]
        XCTAssertTrue(capped.waitForExistence(timeout: 5), "The third session should explain the daily cap")
        waitForLabel(capped, toEqual: "Heute bist du schon Held genug!")
        XCTAssertFalse(
            app.staticTexts["celebrationCoins"].exists,
            "A capped session must not show a coin reward"
        )
        XCTAssertTrue(continueButton.waitForExistence(timeout: 10))
        continueButton.tap()

        XCTAssertTrue(startButton.waitForExistence(timeout: 10))
        waitForLabel(app.staticTexts["coinTotal"], toEqual: "2")
        waitForLabel(app.staticTexts["todayStatus"], toEqual: "Heute schon 2× geputzt")
        app.terminate()
    }

    /// Localization smoke (#9): English and Simplified Chinese catalogs load
    /// and drive the Home labels without falling back to German.
    @MainActor
    func testEnglishAndChineseLocalization() throws {
        let english = launchApp(reset: true, language: "en")
        let startEn = english.buttons["startButton"]
        XCTAssertTrue(startEn.waitForExistence(timeout: 15))
        XCTAssertTrue(startEn.label.contains("Start brushing"), "Unexpected English start label: \(startEn.label)")
        XCTAssertTrue(english.buttons["parentsButton"].label.contains("Parents"))
        waitForLabel(english.staticTexts["todayStatus"], toEqual: "Not brushed yet today")
        english.terminate()

        let chinese = launchApp(reset: true, language: "zh-Hans")
        let startZh = chinese.buttons["startButton"]
        XCTAssertTrue(startZh.waitForExistence(timeout: 15))
        XCTAssertTrue(startZh.label.contains("开始刷牙"), "Unexpected Chinese start label: \(startZh.label)")
        XCTAssertTrue(chinese.buttons["parentsButton"].label.contains("家长"))
        waitForLabel(chinese.staticTexts["todayStatus"], toEqual: "今天还没刷牙")
        chinese.terminate()
    }
}
