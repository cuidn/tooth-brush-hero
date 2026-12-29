import BrushCore
import Foundation
import Observation

/// Free-play mosaic workshop state and mutations (#8).
@MainActor
@Observable
final class WorkshopStore {
    @ObservationIgnored private let repository: ProgressRepository

    init(repository: ProgressRepository) {
        self.repository = repository
    }

    var placements: [MosaicPlacement] { repository.workshop.placements }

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
}
