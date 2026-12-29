import Foundation

/// The six possible areas of the mouth used by the app.
///
/// The display names are deliberately kept out of the core package:
/// `BrushCore` is language agnostic so it can be reused if the app is
/// ever localised. German titles live in the app target (`Strings.swift`).
public enum ZoneID: String, Codable, CaseIterable, Sendable, Hashable {
    case obenLinks
    case obenRechts
    case untenLinks
    case untenRechts
    case vorneOben
    case vorneUnten
}

/// One brushing area with a fixed duration.
public struct BrushZone: Identifiable, Equatable, Hashable, Codable, Sendable {
    public let id: ZoneID
    public let duration: TimeInterval

    public init(id: ZoneID, duration: TimeInterval = 30) {
        self.id = id
        // Guard against invalid configurations such as 0 or negative values.
        self.duration = Self.sanitized(duration)
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case duration
    }

    /// Tolerant decoding (#8): a restored `ActiveSessionRecord` could come
    /// from a corrupted or hand-edited save. Unknown zone ids are rejected by
    /// the decoder, while invalid durations fall back to the standard 30 s
    /// instead of producing a zero-length or infinite schedule.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(ZoneID.self, forKey: .id)
        let rawDuration = try container.decodeIfPresent(TimeInterval.self, forKey: .duration) ?? 30
        // A corrupted / hand-edited record falls back to the standard 30 s
        // instead of producing a zero-length schedule (#8).
        self.duration = (rawDuration.isFinite && rawDuration > 0) ? max(0.1, rawDuration) : 30
    }

    private static func sanitized(_ duration: TimeInterval) -> TimeInterval {
        // Preserve the historical clamp for programmatic construction.
        duration.isFinite ? max(0.1, duration) : 0.1
    }
}
