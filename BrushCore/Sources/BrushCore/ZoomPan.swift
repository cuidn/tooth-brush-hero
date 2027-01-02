import Foundation

/// Zoom and pan state of the puzzle reference viewer.
///
/// Pure value type so the limits are testable without UI: the scale stays
/// between `minScale` and `maxScale`, and the picture can never be dragged
/// far enough to leave a gap between its edge and the square view.
/// Non-finite or non-positive input is ignored instead of corrupting the state.
public struct ZoomPan: Equatable, Sendable {
    /// The picture fits the view exactly.
    public static let minScale = 1.0
    /// Enough to make out a single tessera of the mosaic.
    public static let maxScale = 5.0
    /// Scale used by a double-tap on the fitted picture.
    public static let doubleTapScale = 2.5

    public private(set) var scale: Double
    public private(set) var offsetX: Double
    public private(set) var offsetY: Double

    public init() {
        scale = Self.minScale
        offsetX = 0
        offsetY = 0
    }

    public var isZoomed: Bool { scale > Self.minScale }
    public var canZoomIn: Bool { scale < Self.maxScale }
    public var canZoomOut: Bool { scale > Self.minScale }

    /// Sets the scale (clamped) and keeps the offset inside the new limits.
    public mutating func setScale(_ value: Double, viewSide: Double) {
        guard value.isFinite, Self.isUsable(viewSide) else { return }
        scale = min(max(value, Self.minScale), Self.maxScale)
        clampOffset(viewSide: viewSide)
    }

    /// Multiplies the scale by `factor` (for the zoom buttons and pinch steps).
    public mutating func zoom(by factor: Double, viewSide: Double) {
        guard factor.isFinite, factor > 0 else { return }
        setScale(scale * factor, viewSide: viewSide)
    }

    /// Moves the picture; the offset is limited to the overhang of the zoomed
    /// picture and is always zero while the picture is not zoomed.
    public mutating func setOffset(x: Double, y: Double, viewSide: Double) {
        guard x.isFinite, y.isFinite, Self.isUsable(viewSide) else { return }
        offsetX = x
        offsetY = y
        clampOffset(viewSide: viewSide)
    }

    /// Double-tap: jump to a detailed view, or back to the fitted picture.
    public mutating func toggle(viewSide: Double) {
        guard Self.isUsable(viewSide) else { return }
        if isZoomed {
            reset()
        } else {
            setScale(Self.doubleTapScale, viewSide: viewSide)
        }
    }

    public mutating func reset() {
        self = ZoomPan()
    }

    private mutating func clampOffset(viewSide: Double) {
        let limit = viewSide * (scale - Self.minScale) / 2
        offsetX = min(max(offsetX, -limit), limit)
        offsetY = min(max(offsetY, -limit), limit)
    }

    private static func isUsable(_ side: Double) -> Bool {
        side.isFinite && side > 0
    }
}
