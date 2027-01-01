import Foundation
import XCTest

@testable import BrushCore

/// Tests for the Arena puzzle model (#43).
final class PuzzleStateTests: XCTestCase {

    /// Deterministic generator for reproducible shuffle tests.
    private struct SeededGenerator: RandomNumberGenerator {
        private var state: UInt64

        init(seed: UInt64) {
            self.state = seed
        }

        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state
        }
    }

    // MARK: - Progress

    func testPlacedCountTracksPlacedPieces() {
        var puzzle = PuzzleState.shuffled(gridSize: 4)
        XCTAssertEqual(puzzle.placedCount, 0)

        puzzle.place(piece: 3, atSlot: 3)
        puzzle.place(piece: 5, atSlot: 5)
        XCTAssertEqual(puzzle.placedCount, 2)

        // A rejected move leaves the count alone.
        puzzle.place(piece: 3, atSlot: 3)
        puzzle.place(piece: 7, atSlot: 8)
        XCTAssertEqual(puzzle.placedCount, 2)

        for piece in 0..<puzzle.pieceCount { puzzle.place(piece: piece, atSlot: piece) }
        XCTAssertEqual(puzzle.placedCount, 16)
    }

    // MARK: - Shuffle

    func testShuffledPuzzleHasAValidPermutationAndEmptyBoard() {
        let puzzle = PuzzleState.shuffled(gridSize: 6)

        XCTAssertEqual(puzzle.gridSize, 6)
        XCTAssertEqual(puzzle.pieceCount, 36)
        XCTAssertEqual(puzzle.board.count, 36)
        XCTAssertTrue(puzzle.board.allSatisfy { $0 == nil })
        XCTAssertEqual(puzzle.tray.sorted(), Array(0..<36))
        XCTAssertEqual(puzzle.tray.count, 36)
        XCTAssertNil(puzzle.completedAt)
        XCTAssertFalse(puzzle.isComplete)
    }

    func testShuffleIsReproducibleWithInjectedGenerator() {
        var firstGenerator = SeededGenerator(seed: 42)
        var secondGenerator = SeededGenerator(seed: 42)
        let first = PuzzleState.shuffled(gridSize: 4, using: &firstGenerator)
        let second = PuzzleState.shuffled(gridSize: 4, using: &secondGenerator)

        XCTAssertEqual(first, second)
        XCTAssertEqual(first.tray, second.tray)
    }

    func testUnsupportedGridSizeFallsBackToDefault() {
        XCTAssertEqual(PuzzleState(gridSize: 5).gridSize, 8)
        XCTAssertEqual(PuzzleState(gridSize: 5).pieceCount, 64)
        XCTAssertEqual(PuzzleState(gridSize: 0).gridSize, 8)
    }

    // MARK: - Placement

    func testPlacingCorrectPieceMovesItFromTrayToBoard() {
        var puzzle = PuzzleState.shuffled(gridSize: 4)
        let piece = puzzle.tray[0]

        XCTAssertTrue(puzzle.place(piece: piece, atSlot: piece))
        XCTAssertEqual(puzzle.board[piece], piece)
        XCTAssertFalse(puzzle.tray.contains(piece))
        XCTAssertEqual(puzzle.tray.count, 15)
    }

    func testWrongOccupiedOrUnknownPlacementIsRejectedWithoutChanges() {
        var puzzle = PuzzleState.shuffled(gridSize: 4)
        let piece = puzzle.tray[0]
        let wrongSlot = (piece + 1) % puzzle.pieceCount
        let before = puzzle

        XCTAssertFalse(puzzle.place(piece: piece, atSlot: wrongSlot))
        XCTAssertEqual(puzzle, before)

        XCTAssertTrue(puzzle.place(piece: piece, atSlot: piece))
        let afterFirst = puzzle
        // The slot is occupied now.
        let other = puzzle.tray[0]
        XCTAssertFalse(puzzle.place(piece: other, atSlot: piece))
        XCTAssertEqual(puzzle, afterFirst)
        // The piece was already placed and is no longer in the tray.
        XCTAssertFalse(puzzle.place(piece: piece, atSlot: piece))
        XCTAssertEqual(puzzle, afterFirst)
        // Unknown piece ids are rejected.
        XCTAssertFalse(puzzle.place(piece: 99, atSlot: 99))
        XCTAssertFalse(puzzle.place(piece: -1, atSlot: -1))
        XCTAssertEqual(puzzle, afterFirst)
    }

    func testCompletingEveryPieceMakesThePuzzleComplete() {
        var puzzle = PuzzleState.shuffled(gridSize: 4)
        let count = puzzle.pieceCount

        for piece in 0..<count {
            XCTAssertFalse(puzzle.isComplete)
            XCTAssertTrue(puzzle.place(piece: piece, atSlot: piece))
        }

        XCTAssertTrue(puzzle.tray.isEmpty)
        XCTAssertTrue(puzzle.isComplete)
        XCTAssertNil(puzzle.completedAt)
        XCTAssertEqual(puzzle.board, (0..<count).map { Optional($0) })
    }

    func testMarkCompletedOnlySetsTheFirstDateOnCompletePuzzles() {
        var puzzle = PuzzleState.shuffled(gridSize: 4)
        let firstDate = Date(timeIntervalSince1970: 1_000)
        let secondDate = Date(timeIntervalSince1970: 2_000)

        puzzle.markCompleted(at: firstDate)
        XCTAssertNil(puzzle.completedAt, "An incomplete puzzle cannot be marked completed")

        for piece in 0..<puzzle.pieceCount {
            puzzle.place(piece: piece, atSlot: piece)
        }
        puzzle.markCompleted(at: firstDate)
        XCTAssertEqual(puzzle.completedAt, firstDate)
        puzzle.markCompleted(at: secondDate)
        XCTAssertEqual(puzzle.completedAt, firstDate, "The first completion date wins")
    }

    // MARK: - Persistence

    func testPuzzleRoundTripsThroughCodable() throws {
        var puzzle = PuzzleState.shuffled(gridSize: 4)
        _ = puzzle.place(piece: 3, atSlot: 3)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        for piece in 0..<puzzle.pieceCount where piece != 3 {
            puzzle.place(piece: piece, atSlot: piece)
        }
        puzzle.markCompleted(at: date)

        let data = try JSONEncoder().encode(puzzle)
        let decoded = try JSONDecoder().decode(PuzzleState.self, from: data)

        XCTAssertEqual(decoded, puzzle)
        XCTAssertTrue(decoded.isComplete)
        XCTAssertEqual(decoded.completedAt, date)
    }

    func testWorkshopStateDecodesLegacyJSONWithoutPuzzle() throws {
        let json = #"{"placements":[]}"#
        let state = try JSONDecoder().decode(WorkshopState.self, from: Data(json.utf8))

        XCTAssertNil(state.puzzle)
        XCTAssertTrue(state.placements.isEmpty)
    }

    func testCorruptPuzzleIsDroppedWithoutLosingPlacements() throws {
        let json = """
            {
              "placements": [
                {"id":"00000000-0000-0000-0000-000000000001","badge":"ersteBuerste","x":0.5,"y":0.5}
              ],
              "puzzle": {"gridSize": 5, "tray": [], "board": []}
            }
            """
        let state = try JSONDecoder().decode(WorkshopState.self, from: Data(json.utf8))

        XCTAssertNil(state.puzzle)
        XCTAssertEqual(state.placements.count, 1)
        XCTAssertEqual(state.placements.first?.badge, .ersteBuerste)
    }

    func testWorkshopStateRejectsInconsistentPuzzleData() throws {
        // Wrong board length.
        let wrongBoard =
            #"{"placements":[],"puzzle":{"gridSize":4,"tray":[0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15],"board":[]}}"#
        let state1 = try JSONDecoder().decode(WorkshopState.self, from: Data(wrongBoard.utf8))
        XCTAssertNil(state1.puzzle)

        // Duplicate / missing tray pieces.
        let wrongTray =
            #"{"placements":[],"puzzle":{"gridSize":4,"tray":[0,0],"board":[null,null,null,null,null,null,null,null,null,null,null,null,null,null,null,null]}}"#
        let state2 = try JSONDecoder().decode(WorkshopState.self, from: Data(wrongTray.utf8))
        XCTAssertNil(state2.puzzle)
    }

    func testWorkshopStateRoundTripsPlacementsAndPuzzleTogether() throws {
        var puzzle = PuzzleState.shuffled(gridSize: 4)
        _ = puzzle.place(piece: 2, atSlot: 2)
        let state = WorkshopState(
            placements: [MosaicPlacement(badge: .ersteBuerste, x: 0.5, y: 0.5)],
            puzzle: puzzle)

        let data = try JSONEncoder().encode(state)
        let decoded = try JSONDecoder().decode(WorkshopState.self, from: data)

        XCTAssertEqual(decoded, state)
    }

    // MARK: - Picture (#48)

    func testPuzzleDefaultsToArenaAndAcceptsTheHelmetPicture() {
        XCTAssertEqual(PuzzleState(gridSize: 4).image, .arena)
        XCTAssertEqual(PuzzleState.shuffled(gridSize: 4).image, .arena)
        XCTAssertEqual(
            PuzzleState.shuffled(gridSize: 4, image: .legionaryHelmet).image,
            .legionaryHelmet)
        XCTAssertEqual(PuzzleImage.allCases, [.arena, .legionaryHelmet])
    }

    func testHelmetPuzzleRoundTripsWithItsImage() throws {
        var puzzle = PuzzleState.shuffled(gridSize: 4, image: .legionaryHelmet)
        _ = puzzle.place(piece: 1, atSlot: 1)

        let data = try JSONEncoder().encode(puzzle)
        let decoded = try JSONDecoder().decode(PuzzleState.self, from: data)

        XCTAssertEqual(decoded, puzzle)
        XCTAssertEqual(decoded.image, .legionaryHelmet)
        XCTAssertEqual(decoded.board[1], 1)
    }

    func testLegacyOrUnknownPuzzleImageFallsBackToArena() throws {
        let data = try JSONEncoder().encode(PuzzleState.shuffled(gridSize: 4))
        var object = try XCTUnwrap(
            (try JSONSerialization.jsonObject(with: data)) as? [String: Any])
        object.removeValue(forKey: "image")

        let legacy = try JSONDecoder().decode(
            PuzzleState.self, from: try JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(legacy.image, .arena)

        object["image"] = "unknown-picture"
        let unknown = try JSONDecoder().decode(
            PuzzleState.self, from: try JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(unknown.image, .arena)
    }
}
