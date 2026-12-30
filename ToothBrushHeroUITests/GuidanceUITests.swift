import XCTest

/// Brushing guidance (outside / inside / chewing surfaces), the first-run
/// onboarding and the parent re-brush reminder (#6).
final class GuidanceUITests: UITestCase {
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        var attempts = 0
        while !(element.exists && element.isHittable) && attempts < 6 {
            app.swipeUp()
            attempts += 1
        }
        XCTAssertTrue(element.exists && element.isHittable, "\(element) should be reachable")
    }

    /// The intro appears on the first launch, walks through three pages, is
    /// remembered and does not return after a relaunch.
    @MainActor
    func testOnboardingWalkThroughIsShownOnce() throws {
        let app = launchApp(reset: true, skipOnboarding: false)

        let title = app.staticTexts["onboardingTitle"]
        XCTAssertTrue(title.appears(timeout: 15), "The intro should open on a fresh install")
        waitForLabel(title, toEqual: "Ave, Held!")

        app.buttons["onboardingNext"].tap()
        waitForLabel(title, toEqual: "Alle Zahnflächen putzen")
        waitForLabel(
            app.staticTexts["onboardingMessage"],
            toEqual:
                "Jeder Bereich dauert 30 Sekunden. Putze außen und innen sowie die Kauflächen, wo es welche gibt. Milo sagt dir, wann du wechselst."
        )
        let guidanceScreenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        guidanceScreenshot.name = "onboarding-guidance"
        guidanceScreenshot.lifetime = .keepAlways
        add(guidanceScreenshot)
        app.buttons["onboardingNext"].tap()
        waitForLabel(title, toEqual: "Für Eltern")
        XCTAssertFalse(app.buttons["onboardingSkip"].exists, "The last page has nothing left to skip")

        let start = app.buttons["onboardingStart"]
        XCTAssertTrue(start.appears(timeout: 5))
        start.tap()
        XCTAssertTrue(app.buttons["startButton"].appears(timeout: 10), "Home should appear after the intro")
        XCTAssertFalse(title.exists)

        app.terminate()
        let relaunched = launchApp(reset: false, skipOnboarding: false)
        XCTAssertTrue(relaunched.buttons["startButton"].appears(timeout: 15))
        XCTAssertFalse(relaunched.staticTexts["onboardingTitle"].exists, "The intro is shown only once")
    }

    @MainActor
    func testGuidanceOnboardingFitsAtAccessibilityTextSize() throws {
        let app = launchApp(
            reset: true, contentSizeCategory: "UICTContentSizeCategoryAccessibilityL", skipOnboarding: false)
        let next = app.buttons["onboardingNext"]
        XCTAssertTrue(next.appears(timeout: 15))
        next.tap()
        let message = app.staticTexts["onboardingMessage"]
        waitForLabel(
            message,
            toEqual:
                "Jeder Bereich dauert 30 Sekunden. Putze außen und innen sowie die Kauflächen, wo es welche gibt. Milo sagt dir, wann du wechselst."
        )
        XCTAssertTrue(app.windows.firstMatch.frame.contains(message.frame), "The guidance text should fit on screen")
        XCTAssertTrue(next.isHittable, "The next button should remain reachable")
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = "onboarding-guidance-accessibility"
        screenshot.lifetime = .keepAlways
        add(screenshot)
    }

    /// Skipping closes the intro at once; the parent settings can replay it and
    /// switch on the re-brush reminder, which then shows after a session.
    @MainActor
    func testSkipReplayFromSettingsAndRebrushReminder() throws {
        let app = launchApp(reset: true, skipOnboarding: false)

        let skip = app.buttons["onboardingSkip"]
        XCTAssertTrue(skip.appears(timeout: 15))
        skip.tap()
        XCTAssertTrue(app.buttons["startButton"].appears(timeout: 10))

        unlockParentGate(in: app)
        let reminder = app.switches["rebrushToggle"]
        scrollTo(reminder, in: app)
        XCTAssertEqual(reminder.value as? String, "0", "The reminder is opt-in")
        reminder.tap()
        XCTAssertEqual(reminder.value as? String, "1")

        let replay = app.buttons["replayOnboardingButton"]
        scrollTo(replay, in: app)
        replay.tap()
        let title = app.staticTexts["onboardingTitle"]
        XCTAssertTrue(title.appears(timeout: 10), "Replay should show the intro again")
        waitForLabel(title, toEqual: "Ave, Held!")
        app.buttons["onboardingSkip"].tap()
        XCTAssertFalse(title.exists)

        // Back on Home (leave the settings), finish a short session.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 10))
        startButton.tap()
        XCTAssertTrue(
            app.staticTexts["rebrushReminder"].appears(timeout: 40),
            "The celebration should remind parents to re-brush"
        )
        waitForLabel(
            app.staticTexts["rebrushReminder"],
            toEqual: "Eltern: Schaut nach dem Putzen nach und helft bei Stellen, die noch nicht sauber sind.")
    }

    /// The session names the surface to brush and moves on every third of an area.
    @MainActor
    func testSessionShowsTheSurfaceAndMovesOn() throws {
        let app = launchApp(reset: true, zoneSeconds: "9")

        let startButton = app.buttons["startButton"]
        XCTAssertTrue(startButton.appears(timeout: 15))
        startButton.tap()

        let guide = app.otherElements["surfaceGuide"]
        XCTAssertTrue(guide.appears(timeout: 15), "The session should show the surface guide")
        waitForLabel(guide, toEqual: "Oben links · Außenflächen", timeout: 5)
        XCTAssertEqual(guide.value as? String, "Kleine Kreise, sanft andrücken.")
        waitForLabel(guide, toEqual: "Oben links · Innenflächen", timeout: 8)
        waitForLabel(guide, toEqual: "Oben links · Kauflächen", timeout: 8)
        // The next area starts with the outside again.
        waitForLabel(guide, toEqual: "Vorne oben · Außenflächen", timeout: 8)
    }

    @MainActor
    func testBrushingCueFitsAtAccessibilityTextSize() throws {
        let app = launchApp(
            reset: true, zoneSeconds: "60", contentSizeCategory: "UICTContentSizeCategoryAccessibilityL")
        XCTAssertTrue(app.buttons["startButton"].appears(timeout: 15))
        app.buttons["startButton"].tap()
        let guide = app.otherElements["surfaceGuide"]
        XCTAssertTrue(guide.appears(timeout: 15))
        XCTAssertTrue(guide.isHittable)
        XCTAssertTrue(app.windows.firstMatch.frame.contains(guide.frame), "The full cue should fit on screen")
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = "brushing-cue-accessibility"
        image.lifetime = .keepAlways
        add(image)
    }

    /// Localization smoke test of the new copy in English and Chinese.
    @MainActor
    func testOnboardingAndGuidanceAreLocalized() throws {
        let english = launchApp(reset: true, language: "en", skipOnboarding: false)
        let enTitle = english.staticTexts["onboardingTitle"]
        XCTAssertTrue(enTitle.appears(timeout: 15))
        waitForLabel(enTitle, toEqual: "Ave, hero!")
        english.buttons["onboardingNext"].tap()
        waitForLabel(enTitle, toEqual: "Brush each surface")
        waitForLabel(
            english.staticTexts["onboardingMessage"],
            toEqual:
                "Each area takes 30 seconds. Brush the outside and inside, and the chewing surfaces where needed. Milo tells you when to switch."
        )
        english.buttons["onboardingNext"].tap()
        waitForLabel(
            english.staticTexts["onboardingMessage"],
            toEqual:
                "Check how brushing went and help clean any missed areas. The parent area (behind a short maths question) has settings, a re-brush reminder and tips."
        )
        english.terminate()

        // This checks the initial cue only; leave time for a slow simulator to settle.
        let chinese = launchApp(reset: true, zoneSeconds: "300", language: "zh-Hans", skipOnboarding: false)
        let zhTitle = chinese.staticTexts["onboardingTitle"]
        XCTAssertTrue(zhTitle.appears(timeout: 15))
        waitForLabel(zhTitle, toEqual: "Ave，小英雄！")
        chinese.buttons["onboardingNext"].tap()
        waitForLabel(zhTitle, toEqual: "刷净每个牙面")
        waitForLabel(
            chinese.staticTexts["onboardingMessage"],
            toEqual: "每个区域刷 30 秒。刷外侧和内侧，有咀嚼面的地方也要刷。米洛会提醒你什么时候换。")
        chinese.buttons["onboardingNext"].tap()
        waitForLabel(
            chinese.staticTexts["onboardingMessage"],
            toEqual: "刷牙后请检查，并帮助刷干净遗漏的地方。家长区（需回答一道简单算术题）里有设置、再刷提醒和小贴士。")
        chinese.buttons["onboardingStart"].tap()
        XCTAssertTrue(chinese.buttons["startButton"].appears(timeout: 15))
        chinese.buttons["startButton"].tap()
        let zhGuide = chinese.otherElements["surfaceGuide"]
        XCTAssertTrue(zhGuide.appears(timeout: 15))
        waitForLabel(zhGuide, toEqual: "左上 · 外侧", timeout: 5)
        chinese.terminate()

        let session = launchApp(reset: true, zoneSeconds: "9", language: "en")
        session.buttons["startButton"].tap()
        let guide = session.otherElements["surfaceGuide"]
        XCTAssertTrue(guide.appears(timeout: 15))
        waitForLabel(guide, toEqual: "Top left · Outside", timeout: 5)
        waitForLabel(guide, toEqual: "Top left · Inside", timeout: 8)
    }
}
