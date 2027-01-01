import Foundation

/// The picture shown behind a mosaic puzzle (#48).
public enum PuzzleImage: String, Codable, CaseIterable, Sendable {
    case arena
    case legionaryHelmet
}

/// The Arena mosaic puzzle in the "Mosaik-Werkstatt" (#43).
///
/// Pure value type: it knows which picture and pieces exist, where each placed
/// piece sits and whether every piece has reached its correct slot. It never
/// uses a wall clock itself; the app records the completion time with the
/// injected clock.
public struct PuzzleState: Codable, Equatable, Sendable {
    /// Grid sizes offered to the child. Larger grids mean more pieces.
    public static let allowedGridSizes = [4, 6, 8]
    /// Default grid: 8 × 8 = 64 pieces.
    public static let defaultGridSize = 8

    /// Number of rows and columns.
    public private(set) var gridSize: Int
    /// Picture the tiles are cut from. `arena` is the default for old saves.
    public private(set) var image: PuzzleImage
    /// Piece ids that still sit in the tray, in the shuffled tray order.
    /// A piece id is also its correct slot index (0..<pieceCount).
    public private(set) var tray: [Int]
    /// Slot index → piece id. `nil` means the slot is still empty.
    public private(set) var board: [Int?]
    /// When the first completion was recorded, if any.
    public private(set) var completedAt: Date?

    /// Total number of pieces in the puzzle.
    public var pieceCount: Int { gridSize * gridSize }

    /// Number of pieces already on the board.
    public var placedCount: Int { pieceCount - tray.count }

    /// True when every piece sits in its correct slot and the tray is empty.
    public var isComplete: Bool {
        guard board.count == pieceCount, tray.isEmpty else { return false }
        for (slot, piece) in board.enumerated() where piece != slot {
            return false
        }
        return true
    }

    /// Creates a fresh shuffled puzzle with the given grid size and picture.
    /// Unsupported sizes fall back to the default (8 × 8).
    public init(
        gridSize: Int = PuzzleState.defaultGridSize,
        image: PuzzleImage = .arena
    ) {
        self = Self.makeShuffled(gridSize: gridSize, image: image)
    }

    /// Creates a fresh shuffled puzzle using the system random generator.
    public static func shuffled(
        gridSize: Int = PuzzleState.defaultGridSize,
        image: PuzzleImage = .arena
    ) -> PuzzleState {
        var generator = SystemRandomNumberGenerator()
        return shuffled(gridSize: gridSize, image: image, using: &generator)
    }

    /// Creates a fresh shuffled puzzle using an injected generator, so tests
    /// can reproduce the tray order.
    public static func shuffled<G: RandomNumberGenerator>(
        gridSize: Int = PuzzleState.defaultGridSize,
        image: PuzzleImage = .arena,
        using generator: inout G
    ) -> PuzzleState {
        makeShuffled(gridSize: gridSize, image: image, using: &generator)
    }

    /// Places a piece from the tray into its correct slot.
    ///
    /// Only a piece that is still in the tray, on an empty slot, and that
    /// matches its correct slot (`piece == slot`) is accepted. A wrong slot,
    /// an occupied slot or an unknown piece returns `false` and changes nothing.
    @discardableResult
    public mutating func place(piece: Int, atSlot slot: Int) -> Bool {
        guard slot >= 0, slot < pieceCount, piece == slot,
            board.indices.contains(slot), board[slot] == nil,
            let trayIndex = tray.firstIndex(of: piece)
        else { return false }
        tray.remove(at: trayIndex)
        board[slot] = piece
        return true
    }

    /// Records the completion time of a complete puzzle. The first recorded
    /// date wins; incomplete puzzles and repeated calls change nothing.
    public mutating func markCompleted(at date: Date) {
        guard isComplete, completedAt == nil else { return }
        completedAt = date
    }

    // MARK: - Codable

    private enum CodingKeys: String, CodingKey {
        case gridSize
        case image
        case tray
        case board
        case completedAt
    }

    /// Strict validation of persisted puzzle data. A corrupt puzzle is rejected
    /// here so `WorkshopState` can drop just that element and keep the rest of
    /// the save (placements and other progress) intact.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let gridSize = try container.decode(Int.self, forKey: .gridSize)
        guard Self.allowedGridSizes.contains(gridSize) else {
            throw DecodingError.dataCorruptedError(
                forKey: .gridSize, in: container,
                debugDescription: "Unsupported puzzle grid size")
        }
        let count = gridSize * gridSize
        let board = try container.decode([Int?].self, forKey: .board)
        guard board.count == count else {
            throw DecodingError.dataCorruptedError(
                forKey: .board, in: container,
                debugDescription: "Puzzle board does not match the grid size")
        }
        var placed: Set<Int> = []
        for (slot, piece) in board.enumerated() {
            guard let piece else { continue }
            guard piece == slot, placed.insert(piece).inserted else {
                throw DecodingError.dataCorruptedError(
                    forKey: .board, in: container,
                    debugDescription: "Puzzle board must hold each piece once in its correct slot")
            }
        }
        let tray = try container.decode([Int].self, forKey: .tray)
        guard tray.count == count - placed.count,
            Set(tray).count == tray.count,
            Set(tray).union(placed) == Set(0..<count)
        else {
            throw DecodingError.dataCorruptedError(
                forKey: .tray, in: container,
                debugDescription: "Puzzle tray must hold each unplaced piece exactly once")
        }
        // Old saves have no image key; an unknown value also falls back to
        // the Arena picture instead of invalidating the saved progress.
        let image = (try? container.decodeIfPresent(PuzzleImage.self, forKey: .image)) ?? .arena
        let completedAt = try container.decodeIfPresent(Date.self, forKey: .completedAt)
        let puzzle = PuzzleState(
            validatedGridSize: gridSize, image: image, tray: tray, board: board,
            completedAt: completedAt)
        guard completedAt == nil || puzzle.isComplete else {
            throw DecodingError.dataCorruptedError(
                forKey: .completedAt, in: container,
                debugDescription: "Only a complete puzzle can have a completion date")
        }
        self = puzzle
    }

    // MARK: - Private

    private init(
        validatedGridSize gridSize: Int,
        image: PuzzleImage,
        tray: [Int],
        board: [Int?],
        completedAt: Date?
    ) {
        self.gridSize = gridSize
        self.image = image
        self.tray = tray
        self.board = board
        self.completedAt = completedAt
    }

    private static func normalizedGridSize(_ size: Int) -> Int {
        allowedGridSizes.contains(size) ? size : defaultGridSize
    }

    private static func makeShuffled(gridSize: Int, image: PuzzleImage) -> PuzzleState {
        var generator = SystemRandomNumberGenerator()
        return makeShuffled(gridSize: gridSize, image: image, using: &generator)
    }

    private static func makeShuffled<G: RandomNumberGenerator>(
        gridSize: Int,
        image: PuzzleImage,
        using generator: inout G
    ) -> PuzzleState {
        let size = normalizedGridSize(gridSize)
        let count = size * size
        var tray = Array(0..<count)
        tray.shuffle(using: &generator)
        return PuzzleState(
            validatedGridSize: size,
            image: image,
            tray: tray,
            board: Array(repeating: nil, count: count),
            completedAt: nil)
    }
}
