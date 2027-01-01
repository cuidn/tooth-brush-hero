import BrushCore
import UIKit
import XCTest

@testable import ToothBrushHero

@MainActor
final class PuzzleTileCacheTests: XCTestCase {

    /// A `side` × `side` image whose four quadrants are red, green, blue, yellow.
    private func quadrantImage(side: Int) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: side, height: side)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let half = CGFloat(side) / 2
            let colors: [UIColor] = [.red, .green, .blue, .yellow]
            for (index, color) in colors.enumerated() {
                color.setFill()
                context.fill(
                    CGRect(
                        x: CGFloat(index % 2) * half, y: CGFloat(index / 2) * half,
                        width: half, height: half))
            }
        }
    }

    /// RGB of one pixel, read through a known RGBA layout (the renderer's own
    /// buffer is BGRA on device, so its raw bytes cannot be compared directly).
    private func pixelColor(of image: UIImage, x: Int, y: Int) -> [UInt8] {
        guard let cgImage = image.cgImage else { return [] }
        var pixel = [UInt8](repeating: 0, count: 4)
        let drawn = pixel.withUnsafeMutableBytes { buffer -> Bool in
            guard
                let context = CGContext(
                    data: buffer.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                    bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            // Shift the image so that pixel (x, y) lands on the 1 × 1 context.
            context.draw(
                cgImage,
                in: CGRect(x: -x, y: y - cgImage.height + 1, width: cgImage.width, height: cgImage.height))
            return true
        }
        return drawn ? Array(pixel.prefix(3)) : []
    }

    func testCutsOneTilePerPiece() throws {
        let cache = try XCTUnwrap(PuzzleTileCache(image: quadrantImage(side: 100)))
        for gridSize in [4, 6, 8] {
            XCTAssertEqual(cache.tiles(gridSize: gridSize).count, gridSize * gridSize)
        }
    }

    func testTilesCoverTheWholeImageWithoutGapsWhenSideIsNotDivisible() throws {
        let cache = try XCTUnwrap(PuzzleTileCache(image: quadrantImage(side: 100)))
        let tiles = cache.tiles(gridSize: 6)

        let firstRow = (0..<6).map { tiles[$0] }
        XCTAssertEqual(firstRow.reduce(0) { $0 + (($1.cgImage?.width) ?? 0) }, 100)
        let firstColumn = (0..<6).map { tiles[$0 * 6] }
        XCTAssertEqual(firstColumn.reduce(0) { $0 + (($1.cgImage?.height) ?? 0) }, 100)
        XCTAssertTrue(tiles.allSatisfy { ($0.cgImage?.width ?? 0) > 0 && ($0.cgImage?.height ?? 0) > 0 })
    }

    func testTileContentMatchesItsGridCell() throws {
        let cache = try XCTUnwrap(PuzzleTileCache(image: quadrantImage(side: 100)))
        let tiles = cache.tiles(gridSize: 4)

        XCTAssertEqual(pixelColor(of: tiles[0], x: 5, y: 5), [255, 0, 0], "top-left is red")
        XCTAssertEqual(pixelColor(of: tiles[3], x: 5, y: 5), [0, 255, 0], "top-right is green")
        XCTAssertEqual(pixelColor(of: tiles[12], x: 5, y: 5), [0, 0, 255], "bottom-left is blue")
        XCTAssertEqual(pixelColor(of: tiles[15], x: 5, y: 5), [255, 255, 0], "bottom-right is yellow")
    }

    func testTilesAreCachedPerGridSize() throws {
        let cache = try XCTUnwrap(PuzzleTileCache(image: quadrantImage(side: 64)))
        let first = cache.tiles(gridSize: 4)
        let second = cache.tiles(gridSize: 4)
        XCTAssertTrue(zip(first, second).allSatisfy { $0 === $1 }, "Same UIImage instances are reused")
        XCTAssertEqual(cache.builtGridSizes, [4])
    }

    func testUnsupportedGridSizeYieldsNoTilesAndIsNotCached() throws {
        let cache = try XCTUnwrap(PuzzleTileCache(image: quadrantImage(side: 64)))
        XCTAssertTrue(cache.tiles(gridSize: 0).isEmpty)
        XCTAssertTrue(cache.tiles(gridSize: 5).isEmpty)
        XCTAssertTrue(cache.builtGridSizes.isEmpty)
    }

    func testImageWithoutBitmapOrTooSmallForTheGridIsRejected() {
        XCTAssertNil(PuzzleTileCache(image: UIImage()))
        let tiny = quadrantImage(side: 4)
        let cache = PuzzleTileCache(image: tiny)
        XCTAssertNotNil(cache)
        XCTAssertTrue(cache?.tiles(gridSize: 8).isEmpty ?? false, "Fewer pixels than cells")
    }

    func testBundledPicturesHaveSharedTileCaches() throws {
        let arena = try XCTUnwrap(PuzzleTileCache.shared(for: .arena))
        let helmet = try XCTUnwrap(PuzzleTileCache.shared(for: .legionaryHelmet))
        XCTAssertTrue(arena !== helmet)
        XCTAssertEqual(arena.tiles(gridSize: 4).count, 16)
        XCTAssertEqual(helmet.tiles(gridSize: 8).count, 64)
        XCTAssertEqual(PuzzleImage.arena.assetName, "MosaicArena")
        XCTAssertEqual(PuzzleImage.legionaryHelmet.assetName, "PuzzleHelmet")
    }

    func testHelmetPuzzleAssetIsSharpEnoughForTheLargestGrid() throws {
        let image = try XCTUnwrap(UIImage(named: PuzzleImage.legionaryHelmet.assetName))
        let pixels = try XCTUnwrap(image.cgImage)
        XCTAssertEqual(pixels.width, pixels.height, "Puzzle pictures must be square")
        // 8 x 8 tiles drawn at about 41 pt need roughly 120 px each on a 3x screen.
        XCTAssertGreaterThanOrEqual(pixels.width / 8, 120)
        for gridSize in PuzzleState.allowedGridSizes {
            XCTAssertEqual(pixels.width % gridSize, 0, "Tiles should cut evenly at \(gridSize) x \(gridSize)")
        }
    }

    func testPurgeDropsBuiltTilesAndTheyAreRebuiltOnDemand() throws {
        let cache = try XCTUnwrap(PuzzleTileCache(image: quadrantImage(side: 64)))
        _ = cache.tiles(gridSize: 4)
        _ = cache.tiles(gridSize: 8)
        XCTAssertEqual(cache.builtGridSizes, [4, 8])

        cache.purge()
        XCTAssertTrue(cache.builtGridSizes.isEmpty)
        XCTAssertEqual(cache.tiles(gridSize: 4).count, 16, "Tiles come back after a purge")
    }

    func testMemoryWarningPurgesTheSharedCaches() async throws {
        let arena = try XCTUnwrap(PuzzleTileCache.shared(for: .arena))
        _ = arena.tiles(gridSize: 4)
        XCTAssertFalse(arena.builtGridSizes.isEmpty)

        NotificationCenter.default.post(
            name: UIApplication.didReceiveMemoryWarningNotification, object: nil)
        for _ in 0..<50 where !arena.builtGridSizes.isEmpty {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        XCTAssertTrue(arena.builtGridSizes.isEmpty, "A memory warning frees the cut tiles")
    }
}
