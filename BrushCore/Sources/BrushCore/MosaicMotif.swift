import Foundation

/// The Roman picture hidden behind one gate of the in-session mosaic (#39).
///
/// Every gate reveals one self-contained motif instead of a slice of a wide
/// picture, so a finished piece is recognisable on its own. The cases are listed
/// in story order and the last one is the grand finale.
public enum MosaicMotif: String, CaseIterable, Equatable, Sendable {
    case laurel
    case helmet
    case eagle
    case shield
    case amphora
    case colosseum

    /// The motifs for a schedule with `gateCount` gates, in gate order.
    ///
    /// Up to six gates the motifs are spread evenly over the story order, always
    /// starting with `laurel` and ending with `colosseum` (four gates give laurel,
    /// eagle, shield, colosseum), so no motif repeats. More than six gates cycle
    /// through the full list. A count below one is treated as one.
    public static func sequence(forGateCount gateCount: Int) -> [MosaicMotif] {
        let all = allCases
        let count = max(1, gateCount)
        if count > all.count {
            return (0..<count).map { all[$0 % all.count] }
        }
        if count == 1 {
            return [.colosseum]
        }
        let last = Double(all.count - 1)
        return (0..<count).map { index in
            let position = (Double(index) * last / Double(count - 1)).rounded()
            return all[Int(position)]
        }
    }
}

/// Pure helpers for uncovering the active mosaic piece tile by tile (#39).
public enum MosaicReveal {
    /// How many of `cells` tiles are uncovered at `progress` (0...1).
    ///
    /// Monotonic in `progress`: 0 cells at 0 and every cell at 1. Out-of-range and
    /// non-finite progress is clamped, so callers never have to guard.
    public static func uncoveredCount(progress: Double, cells: Int) -> Int {
        guard cells > 0 else { return 0 }
        guard progress.isFinite else { return progress == .infinity ? cells : 0 }
        let clamped = min(1, max(0, progress))
        return min(cells, Int((clamped * Double(cells)).rounded(.down)))
    }

    /// A deterministic scatter order for the tiles: a permutation of
    /// `0..<cells`. The same `seed` always gives the same order, so the piece
    /// uncovers the same playful way on every run and in every test.
    public static func order(cells: Int, seed: UInt64) -> [Int] {
        guard cells > 0 else { return [] }
        var indices = Array(0..<cells)
        var state = seed &+ 0x9E37_79B9_7F4A_7C15
        func next() -> UInt64 {
            // splitmix64: small, fast and fully deterministic.
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var value = state
            value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
            value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
            return value ^ (value >> 31)
        }
        var index = cells - 1
        while index > 0 {
            let swapIndex = Int(next() % UInt64(index + 1))
            indices.swapAt(index, swapIndex)
            index -= 1
        }
        return indices
    }
}
