import BrushCore
import SwiftUI

/// The Roman mosaic row that fills in gate by gate while brushing (#39).
///
/// Each gate owns one small, self-contained picture (`MosaicMotif`). The three
/// states differ by shape and glyph as well as colour:
/// - **completed**: the full picture, a gold frame and a check seal;
/// - **active**: the picture uncovering tile by tile as the gate progresses, a
///   thick frame and a shield badge with the gate number;
/// - **upcoming**: a covered tile with a dashed outline and the gate number, the
///   same number the mouth map shows.
struct MosaicFrieze: View {
    let gateCount: Int
    let conqueredCount: Int
    var activeGateIndex: Int? = nil
    /// Progress through the active gate (0...1); drives the gradual uncovering.
    var activeProgress: Double = 0

    private static let spacing: CGFloat = 6
    private static let maxTileSize: CGFloat = 64

    private var clampedGates: Int { max(1, gateCount) }
    private var revealed: Int { min(clampedGates, max(0, conqueredCount)) }
    private var motifs: [MosaicMotif] { MosaicMotif.sequence(forGateCount: clampedGates) }

    private func state(at index: Int) -> GateState {
        if index < revealed { return .conquered }
        if index == revealed, activeGateIndex != nil { return .active }
        return .waiting
    }

    var body: some View {
        HStack(spacing: Self.spacing) {
            ForEach(0..<clampedGates, id: \.self) { index in
                MosaicPieceView(
                    motif: motifs[index],
                    number: index + 1,
                    state: state(at: index),
                    progress: state(at: index) == .active ? activeProgress : 0
                )
                .frame(maxWidth: Self.maxTileSize)
            }
        }
        .frame(maxWidth: .infinity)
        // The row keeps its square tiles' height; a crowded screen must shrink
        // something else (the ring) instead of squeezing the pieces away.
        .fixedSize(horizontal: false, vertical: true)
        .shadow(color: Color.ink.opacity(0.14), radius: 8, x: 0, y: 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            String(format: String(localized: "Your mosaic: %d of %d pieces complete"), revealed, clampedGates)
        )
        .accessibilityValue(accessibilityValue)
        .accessibilityIdentifier("mosaicFrieze")
    }

    private var accessibilityValue: String {
        guard activeGateIndex != nil, revealed < clampedGates else { return "" }
        let percent = Int((min(1, max(0, activeProgress)) * 100).rounded(.down))
        return Strings.mosaicActivePiece(motifs[revealed].displayName, percentUncovered: percent)
    }
}

/// One gate's picture, in one of the three states.
private struct MosaicPieceView: View {
    let motif: MosaicMotif
    let number: Int
    let state: GateState
    let progress: Double

    /// The cover is a `grid` x `grid` set of tesserae that are removed one by
    /// one, in a fixed scattered order, as the gate progresses.
    private static let grid = 6

    @Environment(\.appReduceMotion) private var reduceMotion
    @State private var celebrating = false

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

    private var coveredCells: Set<Int> {
        let cells = Self.grid * Self.grid
        switch state {
        case .conquered:
            return []
        case .waiting:
            return Set(0..<cells)
        case .active:
            let order = MosaicReveal.order(cells: cells, seed: UInt64(number))
            let uncovered = MosaicReveal.uncoveredCount(progress: progress, cells: cells)
            return Set(order.dropFirst(uncovered))
        }
    }

    var body: some View {
        ZStack {
            Image("MosaicPiece-\(motif.rawValue)")
                .resizable()
                .interpolation(.none)
                .aspectRatio(1, contentMode: .fit)
            if state != .conquered {
                MosaicCover(grid: Self.grid, covered: coveredCells)
            }
            if state == .waiting {
                Text("\(number)")
                    .font(Typography.fixed(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.ivory)
                    .shadow(color: Color.ink.opacity(0.55), radius: 2, x: 0, y: 1)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(shape)
        .overlay(frame)
        .overlay(alignment: .topLeading) {
            if state == .active { badge(symbol: "shield.fill", text: "\(number)") }
        }
        .overlay(alignment: .bottomTrailing) {
            if state == .conquered { badge(symbol: "checkmark", text: nil) }
        }
        .scaleEffect(celebrating ? 1.14 : 1)
        .shadow(color: Color.gold.opacity(celebrating ? 0.9 : 0), radius: 8)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.4), value: state)
        .onChange(of: state) { old, new in
            guard old == .active, new == .conquered, !reduceMotion else { return }
            withAnimation(.spring(response: 0.25, dampingFraction: 0.45)) { celebrating = true }
            Task {
                try? await Task.sleep(for: .milliseconds(300))
                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { celebrating = false }
            }
        }
    }

    @ViewBuilder
    private var frame: some View {
        switch state {
        case .conquered:
            shape.strokeBorder(Color.gold, lineWidth: 2)
        case .active:
            shape.strokeBorder(Color.gold, lineWidth: 3.5)
        case .waiting:
            shape.strokeBorder(
                Color.terracottaDeep.opacity(0.85),
                style: StrokeStyle(lineWidth: 2, dash: [4, 3])
            )
        }
    }

    /// A small round badge: a shield with the gate number on the active tile, a
    /// check on a completed one. Shape and glyph, not only colour.
    private func badge(symbol: String, text: String?) -> some View {
        ZStack {
            Circle().fill(state == .active ? Color.terracotta : Color.laurel)
            Circle().strokeBorder(Color.ivory, lineWidth: 1.5)
            if let text {
                Text(text)
                    .font(Typography.fixed(size: 12, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color.ivory)
            } else {
                Image(systemName: symbol)
                    .font(Typography.fixed(size: 11, weight: .heavy))
                    .foregroundStyle(Color.ivory)
            }
        }
        .frame(width: 22, height: 22)
        .offset(x: state == .active ? -4 : 4, y: state == .active ? -4 : 4)
    }
}

/// Terracotta tesserae covering the cells of a piece that are not uncovered yet.
private struct MosaicCover: View {
    let grid: Int
    let covered: Set<Int>

    var body: some View {
        Canvas { context, size in
            let cell = size.width / CGFloat(grid)
            for index in covered {
                let row = index / grid
                let col = index % grid
                let variation = Double((row * 31 + col * 17) % 5) / 5.0
                let color = Color(
                    red: 0.69 + 0.05 * variation,
                    green: 0.24 + 0.04 * variation,
                    blue: 0.16 + 0.03 * variation
                )
                let rect = CGRect(
                    x: CGFloat(col) * cell + 0.6,
                    y: CGFloat(row) * cell + 0.6,
                    width: cell - 1.2,
                    height: cell - 1.2
                )
                context.fill(Path(roundedRect: rect, cornerRadius: 1.5), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }
}
