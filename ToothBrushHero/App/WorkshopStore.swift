import BrushCore
import Foundation
import Observation

/// Free-play mosaic workshop state and mutations (#8).
@MainActor
@Observable
final class WorkshopStore {
    @ObservationIgnored private let repository: ProgressRepository
    @ObservationIgnored private let clock: AppClock

    init(repository: ProgressRepository, clock: AppClock) {
        self.repository = repository
        self.clock = clock
    }

    var placements: [MosaicPlacement] { repository.workshop.placements }

    /// The Arena puzzle in progress or completed, if the child has started one (#45).
    var puzzle: PuzzleState? { repository.workshop.puzzle }

    /// Adds a sticker for an unlocked trophy and persists the new mosaic.
    @discardableResult
    func place(_ badge: BadgeID, atX x: Double, y: Double) -> MosaicPlacement? {
        guard repository.rewards.unlockedBadges.contains(badge),
            repository.workshop.placements.count < WorkshopState.maxPlacements
        else {
            return nil
        }
        let placement = repository.updateWorkshop { workshop in
            workshop.place(
                badge: badge,
                x: x,
                y: y,
                unlockedBadges: repository.rewards.unlockedBadges
            )
        }
        guard let placement else { return nil }
        repository.persist()
        return placement
    }

    func move(id: UUID, toX x: Double, y: Double) {
        repository.updateWorkshop { workshop in
            workshop.move(id: id, x: x, y: y)
        }
        repository.persist()
    }

    func remove(id: UUID) {
        repository.updateWorkshop { workshop in
            workshop.remove(id: id)
        }
        repository.persist()
    }

    func clear() {
        repository.updateWorkshop { workshop in
            workshop.removeAll()
        }
        repository.persist()
    }

    // MARK: - Arena puzzle (#45)

    /// Starts a fresh shuffled puzzle with the given grid size and picture and
    /// persists it. The image defaults to the Arena picture for older callers.
    func startPuzzle(gridSize: Int, image: PuzzleImage = .arena) {
        repository.updateWorkshop { workshop in
            workshop.puzzle = PuzzleState.shuffled(gridSize: gridSize, image: image)
        }
        repository.persist()
    }

    /// Places a tray piece into its correct slot. Returns `false` (and saves
    /// nothing) when the puzzle is missing or the move is not allowed. The
    /// completion time is recorded from the injected clock on the last piece.
    @discardableResult
    func placePuzzlePiece(_ piece: Int, atSlot slot: Int) -> Bool {
        guard var puzzle = repository.workshop.puzzle,
            puzzle.place(piece: piece, atSlot: slot)
        else { return false }
        if puzzle.isComplete {
            puzzle.markCompleted(at: clock.now)
        }
        repository.updateWorkshop { workshop in
            workshop.puzzle = puzzle
        }
        repository.persist()
        return true
    }

    /// Removes the current puzzle (used by a new puzzle or tests). The free
    /// mosaic placements are kept.
    func resetPuzzle() {
        guard repository.workshop.puzzle != nil else { return }
        repository.updateWorkshop { workshop in
            workshop.puzzle = nil
        }
        repository.persist()
    }
}
