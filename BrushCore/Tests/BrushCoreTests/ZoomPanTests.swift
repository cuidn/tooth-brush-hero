import XCTest

@testable import BrushCore

/// Tests for the zoom and pan state of the puzzle reference viewer.
final class ZoomPanTests: XCTestCase {

    private let side = 300.0

    func testStartsUnzoomedAndCentered() {
        let zoom = ZoomPan()
        XCTAssertEqual(zoom.scale, 1)
        XCTAssertEqual(zoom.offsetX, 0)
        XCTAssertEqual(zoom.offsetY, 0)
        XCTAssertFalse(zoom.isZoomed)
        XCTAssertTrue(zoom.canZoomIn)
        XCTAssertFalse(zoom.canZoomOut)
    }

    func testScaleIsClampedToTheAllowedRange() {
        var zoom = ZoomPan()
        zoom.setScale(0.2, viewSide: side)
        XCTAssertEqual(zoom.scale, ZoomPan.minScale)

        zoom.setScale(99, viewSide: side)
        XCTAssertEqual(zoom.scale, ZoomPan.maxScale)
        XCTAssertFalse(zoom.canZoomIn)
        XCTAssertTrue(zoom.canZoomOut)

        zoom.setScale(2.5, viewSide: side)
        XCTAssertEqual(zoom.scale, 2.5)
        XCTAssertTrue(zoom.isZoomed)
    }

    func testNonFiniteInputChangesNothing() {
        var zoom = ZoomPan()
        zoom.setScale(2, viewSide: side)
        zoom.setOffset(x: 40, y: -20, viewSide: side)
        let before = zoom

        zoom.setScale(.nan, viewSide: side)
        zoom.setScale(.infinity, viewSide: side)
        zoom.setOffset(x: .nan, y: 1, viewSide: side)
        zoom.setOffset(x: 1, y: -.infinity, viewSide: side)
        zoom.zoom(by: .nan, viewSide: side)
        zoom.setScale(3, viewSide: 0)
        zoom.setScale(3, viewSide: -5)
        XCTAssertEqual(zoom, before)
    }

    func testOffsetCannotMoveThePictureAwayFromTheEdges() {
        var zoom = ZoomPan()
        zoom.setScale(2, viewSide: side)
        // At 2x the picture overhangs by side / 2 = 150 on each axis.
        zoom.setOffset(x: 1_000, y: -1_000, viewSide: side)
        XCTAssertEqual(zoom.offsetX, 150)
        XCTAssertEqual(zoom.offsetY, -150)

        zoom.setOffset(x: -40, y: 25, viewSide: side)
        XCTAssertEqual(zoom.offsetX, -40)
        XCTAssertEqual(zoom.offsetY, 25)
    }

    func testOffsetIsIgnoredWhileNotZoomed() {
        var zoom = ZoomPan()
        zoom.setOffset(x: 80, y: 80, viewSide: side)
        XCTAssertEqual(zoom.offsetX, 0)
        XCTAssertEqual(zoom.offsetY, 0)
    }

    func testZoomingOutReclampsTheOffsetAndResetsAtOne() {
        var zoom = ZoomPan()
        zoom.setScale(3, viewSide: side)
        zoom.setOffset(x: 300, y: 300, viewSide: side)
        XCTAssertEqual(zoom.offsetX, 300)

        zoom.setScale(2, viewSide: side)
        XCTAssertEqual(zoom.offsetX, 150, "Offset shrinks with the allowed overhang")

        zoom.setScale(1, viewSide: side)
        XCTAssertEqual(zoom.offsetX, 0)
        XCTAssertEqual(zoom.offsetY, 0)
    }

    func testZoomByFactorStepsAndStopsAtTheLimits() {
        var zoom = ZoomPan()
        zoom.zoom(by: 1.5, viewSide: side)
        XCTAssertEqual(zoom.scale, 1.5, accuracy: 0.0001)
        zoom.zoom(by: 1.5, viewSide: side)
        XCTAssertEqual(zoom.scale, 2.25, accuracy: 0.0001)
        for _ in 0..<10 { zoom.zoom(by: 1.5, viewSide: side) }
        XCTAssertEqual(zoom.scale, ZoomPan.maxScale)
        for _ in 0..<10 { zoom.zoom(by: 1 / 1.5, viewSide: side) }
        XCTAssertEqual(zoom.scale, ZoomPan.minScale)
    }

    func testDoubleTapTogglesBetweenFitAndDetail() {
        var zoom = ZoomPan()
        zoom.toggle(viewSide: side)
        XCTAssertEqual(zoom.scale, ZoomPan.doubleTapScale)

        zoom.setOffset(x: 50, y: 50, viewSide: side)
        zoom.toggle(viewSide: side)
        XCTAssertEqual(zoom, ZoomPan(), "A second double-tap returns to the fitted picture")
    }

    func testResetClearsScaleAndOffset() {
        var zoom = ZoomPan()
        zoom.setScale(4, viewSide: side)
        zoom.setOffset(x: 100, y: 100, viewSide: side)
        zoom.reset()
        XCTAssertEqual(zoom, ZoomPan())
    }
}
