import BrushCore
import SwiftUI

/// Full-screen, zoomable view of the puzzle's reference picture, so a child
/// (or a parent) can study the mosaic details. Pinch to zoom, drag to move,
/// double-tap to jump in or out; the plus and minus buttons do the same for
/// anyone who cannot pinch. `ZoomPan` owns the limits; this view only maps
/// gestures onto it.
struct PuzzleReferenceView: View {
    let image: PuzzleImage
    let haptics: HapticFeedback

    @Environment(\.dismiss) private var dismiss
    @Environment(\.appReduceMotion) private var reduceMotion
    @State private var zoom = ZoomPan()
    @State private var pinchStart: ZoomPan?
    @State private var dragStart: ZoomPan?

    /// Each zoom button press multiplies the scale by this factor.
    private static let zoomStep = 1.5

    var body: some View {
        GeometryReader { geometry in
            let side = max(1, min(geometry.size.width - 32, geometry.size.height - 240))
            ZStack {
                Color.ink.ignoresSafeArea()
                VStack(spacing: 18) {
                    header
                    picture(side: side)
                    zoomControls(side: side)
                    Text("Pinch to zoom, drag to move, double-tap to zoom in or out.")
                        .scaledFont(13, weight: .medium, design: .rounded)
                        .foregroundStyle(Color.white.opacity(0.75))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("puzzleReferenceViewer")
    }

    // MARK: - Header

    private var header: some View {
        HStack {
            Text(image.title)
                .scaledFont(20, weight: .heavy, design: .rounded)
                .foregroundStyle(Color.white)
            Spacer()
            Button {
                haptics.button()
                dismiss()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "xmark.circle.fill")
                    Text("Close")
                }
                .scaledFont(16, weight: .bold, design: .rounded)
                .foregroundStyle(Color.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Color.gold, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("puzzleReferenceClose")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }

    // MARK: - Picture

    private func picture(side: CGFloat) -> some View {
        Image(image.assetName)
            .resizable()
            .interpolation(.high)
            .aspectRatio(1, contentMode: .fit)
            .frame(width: side, height: side)
            .scaleEffect(zoom.scale)
            .offset(x: zoom.offsetX, y: zoom.offsetY)
            .frame(width: side, height: side)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.gold.opacity(0.85), lineWidth: 3)
            )
            .contentShape(Rectangle())
            .gesture(magnify(side: side).simultaneously(with: drag(side: side)))
            .onTapGesture(count: 2) {
                animated { zoom.toggle(viewSide: Double(side)) }
            }
            .accessibilityElement()
            .accessibilityLabel(
                String(format: String(localized: "Reference image: %@"), image.title)
            )
            .accessibilityValue(zoom.scale.formatted(.percent.precision(.fractionLength(0))))
            .accessibilityAddTraits(.isImage)
            .accessibilityIdentifier("puzzleReferenceImage")
    }

    private func magnify(side: CGFloat) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = pinchStart ?? zoom
                pinchStart = start
                var next = zoom
                next.setScale(start.scale * Double(value.magnification), viewSide: Double(side))
                zoom = next
            }
            .onEnded { _ in pinchStart = nil }
    }

    private func drag(side: CGFloat) -> some Gesture {
        DragGesture()
            .onChanged { value in
                let start = dragStart ?? zoom
                dragStart = start
                var next = zoom
                next.setOffset(
                    x: start.offsetX + Double(value.translation.width),
                    y: start.offsetY + Double(value.translation.height),
                    viewSide: Double(side))
                zoom = next
            }
            .onEnded { _ in dragStart = nil }
    }

    // MARK: - Buttons

    private func zoomControls(side: CGFloat) -> some View {
        HStack(spacing: 20) {
            zoomButton(
                systemImage: "minus.magnifyingglass",
                label: String(localized: "Zoom out"),
                identifier: "puzzleZoomOut",
                enabled: zoom.canZoomOut
            ) {
                zoom.zoom(by: 1 / Self.zoomStep, viewSide: Double(side))
            }
            zoomButton(
                systemImage: "plus.magnifyingglass",
                label: String(localized: "Zoom in"),
                identifier: "puzzleZoomIn",
                enabled: zoom.canZoomIn
            ) {
                zoom.zoom(by: Self.zoomStep, viewSide: Double(side))
            }
        }
    }

    private func zoomButton(
        systemImage: String,
        label: String,
        identifier: String,
        enabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            haptics.button()
            animated(action)
        } label: {
            Image(systemName: systemImage)
                .font(Typography.fixed(size: 24, weight: .bold))
                .foregroundStyle(Color.ink)
                .frame(width: 64, height: 52)
                .background(Color.gold.opacity(enabled ? 1 : 0.35), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    /// Runs a zoom change with a short animation unless Reduce Motion is on.
    private func animated(_ change: () -> Void) {
        if reduceMotion {
            change()
        } else {
            withAnimation(.easeOut(duration: 0.2), change)
        }
    }
}
