import XCTest

/// Puzzle-mode UI smoke test (#47): complete a seeded 4x4 Arena puzzle with
/// its last tile and verify the completion persists across a relaunch.
@MainActor
final class PuzzleUITests: UITestCase {

    func testCompletePuzzleWithLastTile() throws {
        let app = launchApp(reset: true, language: "en", fast: true, seedPuzzleLast: true)
        openPuzzle(in: app)

        let piece = app.buttons["puzzlePiece-15"]
        XCTAssertTrue(piece.appears(timeout: 15), "The last tile should be in the tray")
        waitForHittable(piece)
        piece.tap()

        let slot = app.buttons["puzzleSlot-15"]
        XCTAssertTrue(slot.appears(timeout: 10), "The empty slot should exist on the board")
        waitForHittable(slot)
        slot.tap()

        let complete = app.descendants(matching: XCUIElement.ElementType.any)["puzzleComplete"]
        XCTAssertTrue(complete.appears(timeout: 10), "Completing the puzzle should show the completion card")

        // The completion is persisted across a relaunch without reset (#45).
        app.terminate()
        let relaunched = launchApp(reset: false, language: "en", fast: true)
        openPuzzle(in: relaunched)
        let persisted = relaunched.descendants(matching: XCUIElement.ElementType.any)["puzzleComplete"]
        XCTAssertTrue(persisted.appears(timeout: 10), "The completed puzzle should persist")
    }

    private func openPuzzle(in app: XCUIApplication) {
        let rewardsButton = app.buttons["rewardsButton"]
        XCTAssertTrue(rewardsButton.appears(timeout: 15), "Rewards button should exist")
        waitForHittable(rewardsButton)
        rewardsButton.tap()

        let workshopButton = app.buttons["workshopButton"]
        XCTAssertTrue(workshopButton.appears(timeout: 10), "Workshop entry should exist")
        waitForHittable(workshopButton)
        workshopButton.tap()

        let puzzleSegment = app.segmentedControls.buttons["Puzzle mode"]
        XCTAssertTrue(puzzleSegment.appears(timeout: 10), "Puzzle mode segment should exist")
        waitForHittable(puzzleSegment)
        puzzleSegment.tap()
    }
}
