import Foundation

/// The tooth surface to brush inside an area (KAI method: outer, inner,
/// chewing). Dentists teach brushing the surfaces one after another; the
/// inner and chewing surfaces are the ones children skip most often (#6).
///
/// Display and spoken copy live in the app target, like the zone names.
public enum BrushSurface: String, Codable, CaseIterable, Sendable, Hashable {
    case outer
    case inner
    case chewing
}

extension ZoneID {
    /// The surfaces of this area in brushing order. The front teeth have no
    /// chewing surface, so those areas only get the outside and the inside.
    public var surfaces: [BrushSurface] {
        switch self {
        case .obenLinks, .obenRechts, .untenLinks, .untenRechts:
            [.outer, .inner, .chewing]
        case .vorneOben, .vorneUnten:
            [.outer, .inner]
        }
    }
}

extension BrushZone {
    /// Index into `id.surfaces` for the time spent inside this area.
    ///
    /// The area is divided into equal steps (thirds or halves), so the split
    /// scales with the zone duration and the 30 s schedule stays unchanged.
    /// A boundary belongs to the following step; values outside the area (or
    /// non-finite) clamp to the first/last step.
    public func surfaceIndex(atZoneElapsed elapsed: TimeInterval) -> Int {
        let count = id.surfaces.count
        guard elapsed.isFinite, duration > 0 else { return 0 }
        let fraction = min(1, max(0, elapsed / duration))
        return min(count - 1, Int(fraction * Double(count)))
    }

    public func surface(atZoneElapsed elapsed: TimeInterval) -> BrushSurface {
        id.surfaces[surfaceIndex(atZoneElapsed: elapsed)]
    }
}
