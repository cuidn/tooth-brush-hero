import BrushCore
import Foundation
import Observation

/// Milo's wardrobe selection (#8). The displayed outfit is sanitised against
/// the current reward state so a locked item from an old/hand-edited save is
/// never rendered.
@MainActor
@Observable
final class WardrobeStore {
    @ObservationIgnored private let repository: ProgressRepository

    init(repository: ProgressRepository) {
        self.repository = repository
    }

    var selection: MiloOutfit { repository.outfit }

    /// Milo's active outfit: the saved selection with locked items replaced
    /// by safe defaults.
    var outfit: MiloOutfit {
        repository.outfit.sanitized(for: repository.rewards)
    }

    /// Selects a headgear item. Returns `false` (and changes nothing) when
    /// the item has not been unlocked yet.
    @discardableResult
    func selectHeadgear(_ gear: Headgear) -> Bool {
        guard gear.isUnlocked(by: repository.rewards) else { return false }
        guard repository.outfit.head != gear else { return true }
        var outfit = repository.outfit
        outfit.head = gear
        repository.outfit = outfit
        repository.persist()
        return true
    }

    @discardableResult
    func selectBackgear(_ gear: Backgear) -> Bool {
        guard gear.isUnlocked(by: repository.rewards) else { return false }
        guard repository.outfit.back != gear else { return true }
        var outfit = repository.outfit
        outfit.back = gear
        repository.outfit = outfit
        repository.persist()
        return true
    }

    @discardableResult
    func selectExtragear(_ gear: ExtraGear) -> Bool {
        guard gear.isUnlocked(by: repository.rewards) else { return false }
        guard repository.outfit.extra != gear else { return true }
        var outfit = repository.outfit
        outfit.extra = gear
        repository.outfit = outfit
        repository.persist()
        return true
    }
}
