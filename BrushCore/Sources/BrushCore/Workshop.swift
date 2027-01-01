import Foundation

/// One sticker placed on the mosaic in the "Mosaik-Werkstatt".
///
/// Positions are normalised to 0...1 relative to the square canvas, so the
/// artwork keeps its layout on every screen size.
public struct MosaicPlacement: Codable, Equatable, Hashable, Sendable, Identifiable {
    public let id: UUID
    public let badge: BadgeID
    public var x: Double
    public var y: Double

    public init(id: UUID = UUID(), badge: BadgeID, x: Double, y: Double) {
        self.id = id
        self.badge = badge
        self.x = x
        self.y = y
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case badge
        case x
        case y
    }

    /// Tolerant decoding (#13): a missing id gets a fresh UUID and missing
    /// coordinates fall back to the centre (later clamped by `WorkshopState`).
    /// A placement without a valid badge is invalid and makes the whole
    /// element fail, in which case `WorkshopState` drops just that element.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = (try? container.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        self.badge = try container.decode(BadgeID.self, forKey: .badge)
        self.x = (try? container.decodeIfPresent(Double.self, forKey: .x)) ?? 0.5
        self.y = (try? container.decodeIfPresent(Double.self, forKey: .y)) ?? 0.5
    }
}

/// Decodes one element leniently; a failure yields `nil` instead of failing
/// the surrounding array. Used for lossy workshop placement decoding.
private struct FailableDecodable<Value: Decodable>: Decodable {
    let value: Value?

    init(from decoder: Decoder) throws {
        value = try? Value(from: decoder)
    }
}

/// Persisted free-play mosaic artwork ("Mosaik-Werkstatt").
///
/// Pure data: the workshop has no scoring, no time limit and no effect on
/// brushing rewards. It only remembers which unlocked trophies the child
/// placed where.
public struct WorkshopState: Codable, Equatable, Sendable {
    /// Stickers must stay this far from the canvas edges so they remain
    /// fully visible inside the frame.
    public static let positionMargin = 0.09
    /// Upper bound so repeated taps cannot grow the save blob forever (#13).
    public static let maxPlacements = 40

    public var placements: [MosaicPlacement]
    /// The Arena tile puzzle in progress or completed (#43). `nil` until the
    /// child starts one; old saves without the key decode to `nil`.
    public var puzzle: PuzzleState?

    public init(placements: [MosaicPlacement] = [], puzzle: PuzzleState? = nil) {
        self.placements = Self.normalized(placements)
        self.puzzle = puzzle
    }

    private enum CodingKeys: String, CodingKey {
        case placements
        case puzzle
    }

    /// Lossy decoding (#13): unreadable placements are skipped, valid ones
    /// are clamped into the canvas, duplicate ids are dropped and the list is
    /// capped at `maxPlacements`. `encode(to:)` is synthesised.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var raw: [MosaicPlacement] = []
        if let wrappers = try? container.decodeIfPresent(
            [FailableDecodable<MosaicPlacement>].self,
            forKey: .placements
        ) {
            raw = wrappers.compactMap(\.value)
        }
        self.placements = Self.normalized(raw)
        // A corrupt or unsupported puzzle is dropped on its own without
        // invalidating the mosaic placements or the rest of the save (#43).
        self.puzzle = (try? container.decodeIfPresent(PuzzleState.self, forKey: .puzzle)) ?? nil
    }

    /// Clamps coordinates, removes duplicate ids and enforces the cap.
    private static func normalized(_ raw: [MosaicPlacement]) -> [MosaicPlacement] {
        var result: [MosaicPlacement] = []
        var seen = Set<UUID>()
        for placement in raw {
            guard seen.insert(placement.id).inserted else { continue }
            var copy = placement
            copy.x = clamped(placement.x)
            copy.y = clamped(placement.y)
            result.append(copy)
            if result.count == maxPlacements { break }
        }
        return result
    }

    /// Adds a sticker for an unlocked badge. Returns `nil` (and changes
    /// nothing) when the badge has not been earned yet.
    @discardableResult
    public mutating func place(
        badge: BadgeID,
        x: Double,
        y: Double,
        unlockedBadges: Set<BadgeID>
    ) -> MosaicPlacement? {
        guard unlockedBadges.contains(badge) else { return nil }
        guard placements.count < Self.maxPlacements else { return nil }
        let placement = MosaicPlacement(badge: badge, x: Self.clamped(x), y: Self.clamped(y))
        placements.append(placement)
        return placement
    }

    /// Moves an existing sticker. Unknown ids are ignored.
    public mutating func move(id: UUID, x: Double, y: Double) {
        guard let index = placements.firstIndex(where: { $0.id == id }) else { return }
        placements[index].x = Self.clamped(x)
        placements[index].y = Self.clamped(y)
    }

    public mutating func remove(id: UUID) {
        placements.removeAll { $0.id == id }
    }

    public mutating func removeAll() {
        placements.removeAll()
    }

    /// Clamps a normalised coordinate to the safe area; non-finite values
    /// fall back to the centre instead of corrupting the artwork.
    private static func clamped(_ value: Double) -> Double {
        guard value.isFinite else { return 0.5 }
        return min(1 - positionMargin, max(positionMargin, value))
    }
}
