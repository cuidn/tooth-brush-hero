import XCTest

/// Home-screen features: parent gate and settings, wardrobe, accessibility sizes and
/// localization.
final class HomeAndSettingsUITests: UITestCase {

    /// survives a relaunch.
    @MainActor
    func testWardrobeSelectionPersists() throws {
        let app = launchApp(reset: true)

        let wardrobeButton = app.buttons["wardrobeButton"]
        XCTAssertTrue(wardrobeButton.appears(timeout: 15), "Home should offer the wardrobe")
        wardrobeButton.tap()

        let selection = app.staticTexts["wardrobeSelection"]
        XCTAssertTrue(selection.appears(timeout: 10), "Wardrobe preview should appear")
        waitForLabel(selection, toEqual: "Legionärshelm · Ohne Umhang · Nichts dabei")

        // Locked item: present but disabled, and tapping it changes nothing.
        let locked = app.buttons["wardrobeItem-head-laurel"]
        XCTAssertTrue(locked.exists, "Locked items are still listed with their unlock hint")
        XCTAssertFalse(locked.isEnabled, "Locked items must not be selectable")

        // Equip the bare head ("Ohne Kopfschmuck").
        let noneHead = app.buttons["wardrobeItem-head-none"]
        XCTAssertTrue(noneHead.appears(timeout: 5))
        XCTAssertTrue(noneHead.isEnabled)
        noneHead.tap()
        waitForLabel(selection, toEqual: "Ohne Kopfschmuck · Ohne Umhang · Nichts dabei")

        // Relaunch without reset: the selection must be kept.
        app.terminate()
        let relaunched = launchApp(reset: false)
        let relaunchedWardrobe = relaunched.buttons["wardrobeButton"]
        XCTAssertTrue(relaunchedWardrobe.appears(timeout: 15))
        relaunchedWardrobe.tap()
        let relaunchedSelection = relaunched.staticTexts["wardrobeSelection"]
        XCTAssertTrue(relaunchedSelection.appears(timeout: 10))
        waitForLabel(relaunchedSelection, toEqual: "Ohne Kopfschmuck · Ohne Umhang · Nichts dabei")
    }

    /// verify the mode persisted and the subtitle updated.
    @MainActor
    func testParentGateOpensSettingsAndModePersists() throws {
        let app = launchApp(reset: true)

        unlockParentGate(in: app)

        // Settings screen.
        XCTAssertTrue(app.staticTexts["Sprachführung"].exists)
        XCTAssertTrue(app.staticTexts["Töne"].exists)
        XCTAssertTrue(app.staticTexts["Musik"].exists)

        // Switch to 2 minutes.
        let twoMinutes = app.segmentedControls.buttons["2 Minuten"]
        XCTAssertTrue(twoMinutes.appears(timeout: 5), "Mode picker should offer 2 Minuten")
        twoMinutes.tap()

        // Turn the sound off to check settings persistence too.
        let soundToggle = app.switches["soundToggle"]
        XCTAssertTrue(soundToggle.appears(timeout: 5))
        soundToggle.tap()

        // Turn the Roman march off as well (v1.5).
        let musicToggle = app.switches["musicToggle"]
        XCTAssertTrue(musicToggle.appears(timeout: 5))
        if !musicToggle.isHittable {
            app.swipeUp()
        }
        musicToggle.tap()

        // Relaunch WITHOUT reset to verify persistence.
        app.terminate()
        let relaunched = launchApp(reset: false, zoneSeconds: "30")

        let startButton = relaunched.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 15))
        // The subtitle inside the start button should now say 2 minutes.
        let buttonLabel = startButton.label
        XCTAssertTrue(
            buttonLabel.contains("2 Minuten"),
            "Start button should show the 2-minute mode, got: \(buttonLabel)"
        )

        // Sound and music toggles stay off.
        unlockParentGate(in: relaunched)

        let toggles = relaunched.switches
        XCTAssertTrue(toggles["voiceToggle"].exists)
        XCTAssertTrue(toggles["soundToggle"].exists)
        let soundValue = toggles["soundToggle"].value as? String
        XCTAssertEqual(soundValue, "0", "Sound toggle should remain off after relaunch")
        XCTAssertTrue(toggles["musicToggle"].exists)
        let musicValue = toggles["musicToggle"].value as? String
        XCTAssertEqual(musicValue, "0", "Music toggle should remain off after relaunch")
    }

    /// countdown message, keep the same question and disable the input.
    @MainActor
    func testParentGateLocksAfterThreeWrongAnswers() throws {
        let app = launchApp(reset: true)

        let parentsButton = app.buttons["parentsButton"]
        XCTAssertTrue(parentsButton.appears(timeout: 15))
        parentsButton.tap()

        let question = app.staticTexts["parentGateQuestion"]
        XCTAssertTrue(question.appears(timeout: 10), "Parent gate should appear")
        let questionText = question.label
        let numbers =
            questionText
            .split(whereSeparator: { !$0.isNumber })
            .compactMap { Int($0) }
        XCTAssertEqual(numbers.count, 2, "Question should contain two numbers: \(questionText)")
        let wrongAnswer = numbers[0] * numbers[1] + 1

        let field = app.textFields["parentGateField"]
        XCTAssertTrue(field.appears(timeout: 5))
        let submit = app.buttons["parentGateSubmit"]
        XCTAssertTrue(submit.appears(timeout: 5))

        for attempt in 1...3 {
            field.tap()
            field.typeText("\(wrongAnswer)")
            submit.tap()
            if attempt < 3 {
                XCTAssertTrue(
                    app.staticTexts["parentGateError"].appears(timeout: 5),
                    "A wrong answer should show neutral feedback"
                )
                XCTAssertEqual(question.label, questionText, "The question must not be regenerated")
                XCTAssertTrue(submit.isEnabled, "The gate should still accept attempts before the lock")
            }
        }

        let locked = app.staticTexts["parentGateLocked"]
        XCTAssertTrue(locked.appears(timeout: 5), "Three wrong answers should lock the gate")
        XCTAssertTrue(locked.label.contains("Zu viele Versuche"), "Unexpected lock text: \(locked.label)")
        XCTAssertFalse(field.isEnabled, "The answer field must be disabled during lockout")
        XCTAssertFalse(submit.isEnabled, "Submit must be disabled during lockout")
        XCTAssertEqual(question.label, questionText, "The question must stay the same during the lockout")
        app.terminate()
    }

    /// controls remain reachable at an accessibility Dynamic Type size.
    @MainActor
    func testAccessibilityTextSizeKeepsControlsReachable() throws {
        let app = launchApp(
            reset: true,
            zoneSeconds: "10",
            contentSizeCategory: "UICTContentSizeCategoryAccessibilityL"
        )

        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 15))
        XCTAssertTrue(startButton.isHittable, "Start button should stay reachable at AX text sizes")

        let parentsButton = app.buttons["parentsButton"]
        XCTAssertTrue(parentsButton.appears(timeout: 5))
        parentsButton.tap()

        let question = app.staticTexts["parentGateQuestion"]
        XCTAssertTrue(question.appears(timeout: 10), "Parent gate should appear at AX text sizes")
        let field = app.textFields["parentGateField"]
        let submit = app.buttons["parentGateSubmit"]
        XCTAssertTrue(field.appears(timeout: 5))
        XCTAssertTrue(submit.appears(timeout: 5))
        XCTAssertTrue(field.isEnabled, "The answer field should stay usable at AX text sizes")
        app.terminate()
    }

    /// and drive the Home labels without falling back to German.
    @MainActor
    func testEnglishAndChineseLocalization() throws {
        let english = launchApp(reset: true, language: "en")
        let startEn = english.buttons["startButton"]
        XCTAssertTrue(startEn.appears(timeout: 15))
        XCTAssertTrue(startEn.label.contains("Start brushing"), "Unexpected English start label: \(startEn.label)")
        XCTAssertTrue(startEn.label.contains("6 seconds · 6 areas"), "Unexpected schedule: \(startEn.label)")
        XCTAssertTrue(english.buttons["parentsButton"].label.contains("Parents"))
        waitForLabel(english.staticTexts["todayStatus"], toEqual: "Not brushed yet today")
        english.terminate()

        let chinese = launchApp(reset: true, language: "zh-Hans")
        let startZh = chinese.buttons["startButton"]
        XCTAssertTrue(startZh.appears(timeout: 15))
        XCTAssertTrue(startZh.label.contains("开始刷牙"), "Unexpected Chinese start label: \(startZh.label)")
        XCTAssertTrue(startZh.label.contains("6 秒 · 6 个区域"), "Unexpected schedule: \(startZh.label)")
        XCTAssertTrue(chinese.buttons["parentsButton"].label.contains("家长"))
        waitForLabel(chinese.staticTexts["todayStatus"], toEqual: "今天还没刷牙")
        chinese.terminate()
    }
}
