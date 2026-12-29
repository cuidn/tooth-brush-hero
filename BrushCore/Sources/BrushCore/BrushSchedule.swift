import Foundation

/// The two supported brushing durations.
public enum BrushMode: String, Codable, CaseIterable, Sendable {
    /// 4 quadrants x 30 seconds = 2 minutes.
    case twoMinutes
    /// 6 areas x 30 seconds = 3 minutes (default, dentist recommendation).
    case threeMinutes

    public var totalDuration: TimeInterval {
        switch self {
        case .twoMinutes: 120
        case .threeMinutes: 180
        }
    }

    /// The zones in the order they should be brushed.
    public var zoneIDs: [ZoneID] {
        switch self {
        case .twoMinutes:
            [.obenLinks, .obenRechts, .untenLinks, .untenRechts]
        case .threeMinutes:
            // Left-to-right sweep per row of the mouth map, so the six gates
            // read 1-2-3 / 4-5-6 on screen.
            [.obenLinks, .vorneOben, .obenRechts, .untenLinks, .vorneUnten, .untenRechts]
        }
    }

    /// The standard zone duration (30 seconds).
    public var defaultZoneDuration: TimeInterval { 30 }
}

/// An ordered list of zones. The schedule maps the elapsed time of a
/// session to the zone that should currently be brushed.
public struct BrushSchedule: Equatable, Sendable, Codable {
    public let zones: [BrushZone]

    private enum CodingKeys: String, CodingKey {
        case zones
    }

    /// Rejects empty schedules so a corrupted active-session record can never
    /// produce an index-out-of-range crash later (#8).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let zones = try container.decode([BrushZone].self, forKey: .zones)
        guard !zones.isEmpty else {
            throw DecodingError.dataCorruptedError(
                forKey: .zones,
                in: container,
                debugDescription: "A brushing schedule needs at least one zone."
            )
        }
        self.init(zones: zones)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(zones, forKey: .zones)
    }

    public init(zones: [BrushZone]) {
        precondition(!zones.isEmpty, "A brushing schedule needs at least one zone.")
        self.zones = zones
    }

    /// Standard schedule for a mode. The optional `zoneDuration` exists so
    /// UI tests can shorten a session without changing production behaviour.
    public init(mode: BrushMode, zoneDuration: TimeInterval? = nil) {
        let duration = zoneDuration ?? mode.defaultZoneDuration
        self.init(zones: mode.zoneIDs.map { BrushZone(id: $0, duration: duration) })
    }

    public static let standardTwoMinutes = BrushSchedule(mode: .twoMinutes)
    public static let standardThreeMinutes = BrushSchedule(mode: .threeMinutes)

    public var totalDuration: TimeInterval {
        zones.reduce(0) { $0 + $1.duration }
    }

    public var count: Int { zones.count }

    /// The index of the zone that contains `elapsed`.
    ///
    /// - Negative values clamp to the first zone.
    /// - Values at or beyond the total duration clamp to the last zone.
    /// - A boundary belongs to the following zone (30.0 s starts zone 2).
    public func zoneIndex(at elapsed: TimeInterval) -> Int {
        let clamped = max(0, elapsed)
        var accumulated: TimeInterval = 0
        for (index, zone) in zones.enumerated() {
            accumulated += zone.duration
            if clamped < accumulated {
                return index
            }
        }
        return zones.count - 1
    }

    public func zone(at elapsed: TimeInterval) -> BrushZone {
        zones[zoneIndex(at: elapsed)]
    }

    /// How much of the total session has passed before zone `index` starts.
    public func startTime(ofZoneAt index: Int) -> TimeInterval {
        guard index > 0 else { return 0 }
        let end = min(index, zones.count)
        return zones[0..<end].reduce(0) { $0 + $1.duration }
    }
}
