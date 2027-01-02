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

    func testRestartInProgressPuzzleShufflesAllTilesBackToTheTray() throws {
        let app = launchApp(reset: true, language: "en", fast: true, seedPuzzleLast: true)
        openPuzzle(in: app)

        // The seed leaves only tile 15 in the tray; tile 0 is already on the board.
        XCTAssertTrue(app.buttons["puzzlePiece-15"].appears(timeout: 15))
        XCTAssertFalse(app.buttons["puzzlePiece-0"].exists)

        let restart = app.buttons["restartPuzzleButton"]
        XCTAssertTrue(restart.appears(timeout: 10), "An unfinished puzzle offers a restart")
        waitForHittable(restart)
        restart.tap()

        // Placed tiles would be lost, so the child is asked first.
        let confirm = app.buttons["Restart"]
        XCTAssertTrue(confirm.appears(timeout: 10), "Restart asks for confirmation")
        waitForHittable(confirm)
        confirm.tap()

        let firstTile = app.buttons["puzzlePiece-0"]
        XCTAssertTrue(firstTile.appears(timeout: 10), "A restarted puzzle has every tile in the tray")
    }

    func testStartPuzzleWithLegionaryHelmetPicture() throws {
        let app = launchApp(reset: true, language: "en", fast: true)
        openPuzzle(in: app)

        let helmetOption = app.segmentedControls.buttons["Legionary helmet"]
        XCTAssertTrue(helmetOption.appears(timeout: 10), "The start card should offer the helmet picture")
        waitForHittable(helmetOption)
        helmetOption.tap()

        let start = app.buttons["startPuzzleButton"]
        XCTAssertTrue(start.appears(timeout: 5), "The start card should offer Start puzzle")
        waitForHittable(start)
        start.tap()

        let reference = app.buttons["puzzleReference"]
        XCTAssertTrue(reference.appears(timeout: 10), "The puzzle should show its reference picture")
        XCTAssertTrue(
            reference.label.contains("Legionary helmet"),
            "The reference should name the helmet picture, got: \(reference.label)")
        XCTAssertTrue(
            app.buttons["puzzlePiece-0"].appears(timeout: 10),
            "A new helmet puzzle should offer its tiles in the tray")
    }

    func testChangePictureIsAvailableBeforeAnyTileIsPlaced() throws {
        let app = launchApp(reset: true, language: "en", fast: true)
        openPuzzle(in: app)

        let helmetOption = app.segmentedControls.buttons["Legionary helmet"]
        XCTAssertTrue(helmetOption.appears(timeout: 10))
        waitForHittable(helmetOption)
        helmetOption.tap()
        let start = app.buttons["startPuzzleButton"]
        waitForHittable(start)
        start.tap()

        // Nothing is placed yet, so changing the picture needs no confirmation.
        let change = app.buttons["changePuzzlePictureButton"]
        XCTAssertTrue(change.appears(timeout: 10), "An unfinished puzzle offers Change picture")
        scrollTo(change, in: app)
        change.tap()

        XCTAssertTrue(app.buttons["startPuzzleButton"].appears(timeout: 10), "Back on the start card")
        XCTAssertTrue(
            app.segmentedControls.buttons["Legionary helmet"].isSelected,
            "The picture just used stays selected")
    }

    func testChangePictureAsksBeforeDiscardingPlacedTiles() throws {
        let app = launchApp(reset: true, language: "en", fast: true, seedPuzzleLast: true)
        openPuzzle(in: app)

        let change = app.buttons["changePuzzlePictureButton"]
        XCTAssertTrue(change.appears(timeout: 15))
        scrollTo(change, in: app)
        change.tap()

        let confirm = app.buttons["Choose another picture"]
        XCTAssertTrue(confirm.appears(timeout: 10), "Placed tiles would be lost, so the child is asked")
        XCTAssertFalse(app.buttons["startPuzzleButton"].exists)
        waitForHittable(confirm)
        confirm.tap()

        XCTAssertTrue(app.buttons["startPuzzleButton"].appears(timeout: 10), "Back on the start card")
    }

    func testReferencePictureOpensZoomableViewer() throws {
        let app = launchApp(reset: true, language: "en", fast: true, seedPuzzleLast: true)
        openPuzzle(in: app)

        let reference = app.buttons["puzzleReference"]
        XCTAssertTrue(reference.appears(timeout: 15), "The reference picture is a button")
        waitForHittable(reference)
        reference.tap()

        let image = app.images["puzzleReferenceImage"]
        XCTAssertTrue(image.appears(timeout: 10), "Tapping the reference opens the large picture")
        XCTAssertTrue(image.value as? String == "100%", "It opens fitted, got: \(String(describing: image.value))")
        XCTAssertFalse(app.buttons["puzzleZoomOut"].isEnabled, "Nothing to zoom out of yet")

        let zoomIn = app.buttons["puzzleZoomIn"]
        waitForHittable(zoomIn)
        zoomIn.tap()
        XCTAssertEqual(image.value as? String, "150%")
        XCTAssertTrue(app.buttons["puzzleZoomOut"].isEnabled)

        image.doubleTap()
        XCTAssertEqual(image.value as? String, "100%", "Double-tap on a zoomed picture returns to fitted")

        let close = app.buttons["puzzleReferenceClose"]
        waitForHittable(close)
        close.tap()
        XCTAssertTrue(app.buttons["puzzleReference"].appears(timeout: 10), "Closing returns to the puzzle")
    }

    /// The workshop is a scroll view; the buttons under the tray can sit below the fold.
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<5 where !(element.exists && element.isHittable) {
            app.swipeUp()
        }
        waitForHittable(element)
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
