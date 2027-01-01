import BrushCore
import UIKit

/// Cuts a puzzle picture into puzzle tiles once per grid size (#44, #48).
///
/// Every tile is a small, already decoded bitmap. The puzzle view used to draw
/// the whole picture, scaled up by the grid size and clipped, once per tile
/// (up to 128 large draws for an 8 × 8 board plus tray) and again on every
/// placement. With the cache each tile is a plain blit of a few KB.
///
/// Tile edges are computed from integer pixel boundaries, so the tiles cover
/// the picture exactly even when its side is not divisible by the grid size.
@MainActor
final class PuzzleTileCache {
    private static let arenaCache = PuzzleTileCache(
        image: UIImage(named: PuzzleImage.arena.assetName))
    private static let legionaryHelmetCache = PuzzleTileCache(
        image: UIImage(named: PuzzleImage.legionaryHelmet.assetName))

    /// Frees the cut tiles of the shared caches when the system is short on
    /// memory; they are rebuilt on demand (a few milliseconds per grid).
    private static let memoryWarningObserver: NSObjectProtocol =
        NotificationCenter.default.addObserver(
            forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in
                arenaCache?.purge()
                legionaryHelmetCache?.purge()
            }
        }

    /// The shared cache for a bundled puzzle picture.
    static func shared(for image: PuzzleImage) -> PuzzleTileCache? {
        _ = memoryWarningObserver
        return switch image {
        case .arena: arenaCache
        case .legionaryHelmet: legionaryHelmetCache
        }
    }

    private let source: CGImage
    private var tilesByGridSize: [Int: [UIImage]] = [:]

    /// Returns `nil` when the image has no bitmap to cut.
    init?(image: UIImage?) {
        guard let source = image?.cgImage else { return nil }
        self.source = source
    }

    /// Grid sizes whose tiles have been cut so far.
    var builtGridSizes: [Int] { tilesByGridSize.keys.sorted() }

    /// The tiles of a grid, indexed by piece id (row-major: piece = row × grid + column).
    /// Empty for an unsupported grid size or a picture with fewer pixels than cells.
    func tiles(gridSize: Int) -> [UIImage] {
        guard PuzzleState.allowedGridSizes.contains(gridSize),
            source.width >= gridSize, source.height >= gridSize
        else { return [] }
        if let cached = tilesByGridSize[gridSize] { return cached }
        let tiles = cut(gridSize: gridSize)
        tilesByGridSize[gridSize] = tiles
        return tiles
    }

    /// Drops every cut tile. Later `tiles(gridSize:)` calls cut them again.
    func purge() {
        tilesByGridSize.removeAll()
    }

    private func cut(gridSize: Int) -> [UIImage] {
        var tiles: [UIImage] = []
        tiles.reserveCapacity(gridSize * gridSize)
        for row in 0..<gridSize {
            for column in 0..<gridSize {
                let x0 = column * source.width / gridSize
                let x1 = (column + 1) * source.width / gridSize
                let y0 = row * source.height / gridSize
                let y1 = (row + 1) * source.height / gridSize
                let rect = CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
                tiles.append(render(rect))
            }
        }
        return tiles
    }

    /// Crops `rect` and redraws it into its own bitmap so later draws never
    /// decode or reference the full picture again.
    private func render(_ rect: CGRect) -> UIImage {
        guard let cropped = source.cropping(to: rect) else { return UIImage() }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: rect.size, format: format).image { _ in
            UIImage(cgImage: cropped).draw(in: CGRect(origin: .zero, size: rect.size))
        }
    }
}
