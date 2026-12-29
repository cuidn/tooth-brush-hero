import BrushCore
import Foundation
import Observation

/// Free-play mosaic workshop state and mutations (#8).
@MainActor
@Observable
final class WorkshopStore {
    @ObservationIgnored private let repository: ProgressRepository
    @ObservationIgnored private let rewards: RewardsStore

    init(repository: ProgressRepository, rewards: RewardsStore) {
        self.repository = repository
        self.rewards = rewards
    }

    var placements: [MosaicPlacement] { repository.workshop.placements }

    var unlockedBadgeList: [BadgeID] { rewards.unlockedBadgeList }

    /// Adds a sticker for an unlocked trophy and persists the new mosaic.
    @discardableResult
    func place(_ badge: BadgeID, atX x: Double, y: Double) -> MosaicPlacement? {
        var workshop = repository.workshop
        guard
            let placement = workshop.place(
                badge: badge,
                x: x,
                y: y,
                unlockedBadges: repository.rewards.unlockedBadges
            )
        else {
            return nil
        }
        repository.workshop = workshop
        repository.persist()
        return placement
    }

    func move(id: UUID, toX x: Double, y: Double) {
        var workshop = repository.workshop
        workshop.move(id: id, x: x, y: y)
        repository.workshop = workshop
        repository.persist()
    }

    func remove(id: UUID) {
        var workshop = repository.workshop
        workshop.remove(id: id)
        repository.workshop = workshop
        repository.persist()
    }

    func clear() {
        var workshop = repository.workshop
        workshop.removeAll()
        repository.workshop = workshop
        repository.persist()
    }
}
