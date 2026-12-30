import XCTest

/// Generates the README/docs screenshots. Skipped in normal runs; enabled by
/// `scripts/ci_screenshots.sh` (and the manual "Screenshots" workflow) with
/// `TEST_RUNNER_ZP_SCREENSHOT_RUN=1`. The language comes from
/// `TEST_RUNNER_ZP_SCREENSHOT_LANGUAGE` (`de` default, `en`, `zh-Hans`).
///
/// Navigation uses accessibility identifiers only, so it works in every
/// language. Screens are attached with `lifetime = .keepAlways` and exported
/// from the xcresult by the script; nothing is committed by the test.
/// Real animations are on (no fast mode) so the shots look like the app.
final class ScreenshotUITests: UITestCase {
    private var language: String {
        ProcessInfo.processInfo.environment["ZP_SCREENSHOT_LANGUAGE"].flatMap { $0.isEmpty ? nil : $0 } ?? "de"
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        try XCTSkipUnless(
            ProcessInfo.processInfo.environment["ZP_SCREENSHOT_RUN"] == "1",
            "Screenshot generation is opt-in (scripts/ci_screenshots.sh)"
        )
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func launch(
        reset: Bool,
        zoneSeconds: String = "1",
        skipOnboarding: Bool = true
    ) -> XCUIApplication {
        launchApp(
            reset: reset,
            zoneSeconds: zoneSeconds,
            language: language,
            fast: false,
            seedWardrobe: true,
            skipOnboarding: skipOnboarding
        )
    }

    /// The first number in the mosaic label is the count of completed pieces in
    /// every language ("... 3 von 6 ...", "... 3 of 6 ...", "...已完成 3 / 6 块").
    private func completedPieces(in label: String) -> Int {
        label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.first ?? 0
    }

    private func tap(_ app: XCUIApplication, _ identifier: String, timeout: TimeInterval = 15) {
        let button = app.buttons[identifier]
        XCTAssertTrue(button.appears(timeout: timeout), "\(identifier) should appear")
        waitForHittable(button)
        button.tap()
    }

    private func solveParentGate(in app: XCUIApplication, accessibilitySize: Bool = false) {
        let question = app.staticTexts["parentGateQuestion"]
        XCTAssertTrue(question.appears(timeout: 15))
        let numbers = question.label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        XCTAssertEqual(numbers.count, 2)
        let field = app.textFields["parentGateField"]
        XCTAssertTrue(field.appears(timeout: 5))
        if accessibilitySize {
            app.swipeUp()
        }
        field.tap()
        let answer = "\(numbers[0] * numbers[1])"
        field.typeText(answer)
        XCTAssertEqual(field.value as? String, answer)
        let submit = app.buttons["parentGateSubmit"]
        waitForHittable(submit)
        submit.tap()
    }

    @MainActor
    func testCaptureScreens() throws {
        // First-run introduction: the story page and the page for parents (#6).
        var app = launch(reset: true, skipOnboarding: false)
        XCTAssertTrue(app.buttons["onboardingNext"].appears(timeout: 20))
        capture("onboarding")
        app.buttons["onboardingNext"].tap()
        app.buttons["onboardingNext"].tap()
        XCTAssertTrue(app.buttons["onboardingStart"].appears(timeout: 10))
        Thread.sleep(forTimeInterval: 0.6)  // let the page cross-fade finish
        capture("onboarding-parents")
        app.terminate()

        // Home, with seeded progress (coins, streak, unlocked outfits).
        app = launch(reset: true)
        XCTAssertTrue(app.buttons["startButton"].appears(timeout: 20))
        capture("home")

        // A finished session: the celebration with confetti and rewards.
        app.terminate()
        app = launch(reset: true, zoneSeconds: "0.3")
        tap(app, "startButton")
        XCTAssertTrue(app.staticTexts["celebrationTitle"].appears(timeout: 30))
        XCTAssertTrue(app.buttons["continueButton"].appears(timeout: 15))
        capture("celebration")
        waitForHittable(app.buttons["continueButton"])
        app.buttons["continueButton"].tap()

        // Rewards album and mosaic workshop.
        tap(app, "rewardsButton")
        XCTAssertTrue(app.buttons["workshopButton"].appears(timeout: 15))
        capture("rewards")
        tap(app, "workshopButton")
        let tray = app.buttons["tray-badge-ersteBuerste"]
        if tray.appears(timeout: 10) {
            waitForHittable(tray)
            tray.tap()
        }
        capture("workshop")

        // Wardrobe (relaunch for a clean navigation stack).
        app.terminate()
        app = launch(reset: false)
        tap(app, "wardrobeButton")
        XCTAssertTrue(app.staticTexts["wardrobeSelection"].appears(timeout: 10))
        capture("wardrobe")

        // Parent gate and settings.
        app.terminate()
        app = launch(reset: false)
        tap(app, "parentsButton")
        XCTAssertTrue(app.staticTexts["parentGateQuestion"].appears(timeout: 15))
        capture("parent-gate")
        solveParentGate(in: app)
        XCTAssertTrue(app.switches["voiceToggle"].appears(timeout: 15))
        capture("settings")
        app.terminate()

        // The same screens at an accessibility text size.
        app = launchApp(
            reset: true, zoneSeconds: "30", contentSizeCategory: "UICTContentSizeCategoryAccessibilityL",
            language: language, fast: false, seedWardrobe: true)
        XCTAssertTrue(app.buttons["startButton"].appears(timeout: 20))
        capture("home-accessibility")
        tap(app, "rewardsButton")
        XCTAssertTrue(app.buttons["workshopButton"].appears(timeout: 15))
        waitForHittable(app.buttons["workshopButton"])
        capture("rewards-accessibility")
        app.terminate()
        app = launchApp(
            reset: false, zoneSeconds: "30", contentSizeCategory: "UICTContentSizeCategoryAccessibilityL",
            language: language, fast: false, seedWardrobe: true)
        tap(app, "parentsButton")
        solveParentGate(in: app, accessibilitySize: true)
        XCTAssertTrue(app.switches["voiceToggle"].appears(timeout: 15))
        capture("settings-accessibility")
        app.terminate()
    }

    /// Only the session screens (early and late), for quick layout reviews on a
    /// small iPhone: `ZP_SCREENSHOT_ONLY=testCaptureSession bash scripts/ci_screenshots.sh en`.
    @MainActor
    func testCaptureSession() throws {
        // Brushing session in progress.
        var app = launch(reset: true, zoneSeconds: "60")
        tap(app, "startButton")
        let ring = app.descendants(matching: .any)["timerRing"]
        XCTAssertTrue(ring.appears(timeout: 15))
        let initial = ring.value as? String
        let deadline = Date().addingTimeInterval(10)
        while (ring.value as? String) == initial && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
        capture("session")

        // Late in a session: several pieces done, one uncovering (#39).
        app.terminate()
        app = launch(reset: false, zoneSeconds: "6")
        tap(app, "startButton")
        let mosaic = app.descendants(matching: .any)["mosaicFrieze"]
        XCTAssertTrue(mosaic.appears(timeout: 15))
        let lateDeadline = Date().addingTimeInterval(40)
        while completedPieces(in: mosaic.label) < 3 && Date() < lateDeadline {
            Thread.sleep(forTimeInterval: 0.1)
        }
        Thread.sleep(forTimeInterval: 2.5)  // let the active piece uncover a little
        capture("session-late")
        app.terminate()
    }
}
