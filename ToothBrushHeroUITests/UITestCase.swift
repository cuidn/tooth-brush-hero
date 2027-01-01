import XCTest

extension XCUIElement {
    /// Polls for existence, checking immediately and then every 0.1 s.
    ///
    /// `waitForExistence(timeout:)` makes its first check about one second
    /// after the call even when the element is already on screen, and then
    /// polls once per second. Across ~100 waits that is minutes of dead time
    /// (#20), so UI tests use this instead.
    func appears(timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if exists { return true }
            Thread.sleep(forTimeInterval: 0.1)
        } while Date() < deadline
        return exists
    }
}

/// Shared base for the UI test classes (`SessionFlowUITests`,
/// `HomeAndSettingsUITests`). Xcode runs test *classes* in parallel, so the
/// tests are split across classes of similar duration (#20).
///
/// Tests launch the app with a shortened schedule
/// (1 s per zone) so a complete session takes only 6 seconds while the
/// session screen is still observable by XCTest, and in fast mode
/// (`ZP_UI_TEST_FAST=1`: forced Reduce Motion, 0.25 s celebration delay) so
/// XCTest never waits for animations to go idle (#20). One test
/// (`testNormalAnimationsSmoke`) runs without fast mode to keep real
/// animations covered.
///
/// Flake policy (docs/testing.md): wait on conditions (`appears`,
/// `waitForHittable`, `app.wait(for:)`), never on fixed sleeps. Use
/// `element.appears(timeout:)` rather than `waitForExistence(timeout:)`.
@MainActor
class UITestCase: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - Helpers

    func launchApp(
        reset: Bool,
        zoneSeconds: String = "1",
        contentSizeCategory: String? = nil,
        language: String = "de",
        fast: Bool = true,
        seedWardrobe: Bool = false,
        seedPuzzleLast: Bool = false,
        skipOnboarding: Bool = true
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["ZP_UI_TEST_ZONE_SECONDS"] = zoneSeconds
        if skipOnboarding {
            app.launchEnvironment["ZP_UI_TEST_SKIP_ONBOARDING"] = "1"
        }
        if fast {
            app.launchEnvironment["ZP_UI_TEST_FAST"] = "1"
        }
        if seedWardrobe {
            app.launchEnvironment["ZP_UI_TEST_SEED_WARDROBE"] = "1"
        }
        if seedPuzzleLast {
            app.launchEnvironment["ZP_UI_TEST_SEED_PUZZLE_LAST"] = "1"
        }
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

    func localeIdentifier(for language: String) -> String {
        switch language {
        case "de": "de_DE"
        case "zh-Hans": "zh_CN"
        default: "en_US"
        }
    }

    /// Polls (immediately, then every 0.1 s) until the element's label equals
    /// `expected`.
    func waitForLabel(
        _ element: XCUIElement,
        toEqual expected: String,
        timeout: TimeInterval = 10,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && element.label == expected { return }
            Thread.sleep(forTimeInterval: 0.1)
        }
        let actual = element.exists ? element.label : "<missing>"
        XCTAssertEqual(actual, expected, "Expected label '\(expected)', got '\(actual)'", file: file, line: line)
    }

    /// Polls until the element exists and is hittable. UI transitions (e.g.
    /// dismissing a full-screen cover) can briefly leave elements in the
    /// hierarchy before they accept taps; waiting avoids flaky AX scroll errors.
    func waitForHittable(
        _ element: XCUIElement,
        timeout: TimeInterval = 15,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if element.exists && element.isHittable { return }
            Thread.sleep(forTimeInterval: 0.1)
        }
        XCTAssertTrue(
            element.exists && element.isHittable,
            "Element should be hittable: \(element)",
            file: file,
            line: line
        )
    }

    /// Opens the parent gate from Home, solves the multiplication question and
    /// waits for the settings screen.
    func unlockParentGate(in app: XCUIApplication) {
        let parentsButton = app.buttons["parentsButton"]
        XCTAssertTrue(parentsButton.appears(timeout: 15))
        parentsButton.tap()

        let question = app.staticTexts["parentGateQuestion"]
        XCTAssertTrue(question.appears(timeout: 10), "Parent gate should appear")
        let numbers = question.label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        XCTAssertEqual(numbers.count, 2, "Question should contain two numbers: \(question.label)")

        let field = app.textFields["parentGateField"]
        XCTAssertTrue(field.appears(timeout: 5))
        field.tap()
        field.typeText("\(numbers[0] * numbers[1])")

        let submit = app.buttons["parentGateSubmit"]
        XCTAssertTrue(submit.appears(timeout: 5))
        submit.tap()
        XCTAssertTrue(app.staticTexts["Putzdauer"].appears(timeout: 10), "Settings should open")
    }

    /// Sends the app to the background and waits until it really is there.
    func sendToBackground(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        XCTAssertTrue(
            app.wait(for: .runningBackground, timeout: 10),
            "The app should move to the background"
        )
    }
}
