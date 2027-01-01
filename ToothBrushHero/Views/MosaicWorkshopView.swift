import BrushCore
import SwiftUI

private enum WorkshopMode: String, CaseIterable, Identifiable {
    case free
    case puzzle

    var id: String { rawValue }

    var title: String {
        switch self {
        case .free: String(localized: "Free mode")
        case .puzzle: String(localized: "Puzzle mode")
        }
    }
}

/// "Mosaik-Werkstatt": free-play sticker canvas or the Arena tile puzzle
/// (#44, #45). No scoring, no timer, no time limit – both modes are persisted.
struct MosaicWorkshopView: View {
    @Environment(AppModel.self) private var model
    @State private var showClearConfirmation = false
    @State private var mode: WorkshopMode = .free
    @State private var selectedPuzzleImage: PuzzleImage = .arena

    /// Deterministic spots so repeated taps never pile up on one point.
    private static let spawnSpots: [(x: Double, y: Double)] = [
        (0.50, 0.54), (0.30, 0.36), (0.70, 0.36),
        (0.30, 0.72), (0.70, 0.72), (0.50, 0.25),
        (0.50, 0.80), (0.22, 0.54), (0.78, 0.54),
    ]

    private var placements: [MosaicPlacement] { model.workshop.placements }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    modePicker
                    switch mode {
                    case .free:
                        freeModeContent
                    case .puzzle:
                        puzzleModeContent
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Mosaic workshop")
        .navigationBarTitleDisplayMode(.large)
        .confirmationDialog(
            "Clear everything?",
            isPresented: $showClearConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear all", role: .destructive) {
                model.haptics.button()
                withAnimation(.easeInOut(duration: 0.25)) {
                    model.workshop.clear()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Your stickers will be taken off the mosaic.")
        }
    }

    // MARK: - Mode picker (#45)

    private var modePicker: some View {
        Picker(String(localized: "Workshop mode"), selection: $mode) {
            ForEach(WorkshopMode.allCases) { item in
                Text(item.title).tag(item)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityIdentifier("workshopModePicker")
    }

    @ViewBuilder
    private var freeModeContent: some View {
        canvas
        countLabel
        tray
        if !placements.isEmpty {
            clearButton
        }
    }

    @ViewBuilder
    private var puzzleModeContent: some View {
        if let puzzle = model.workshop.puzzle {
            PuzzleView(
                puzzle: puzzle,
                haptics: model.haptics,
                onPlace: { piece, slot in
                    model.workshop.placePuzzlePiece(piece, atSlot: slot)
                },
                onNewPuzzle: {
                    model.workshop.startPuzzle(
                        gridSize: model.settings.puzzleGridSize, image: puzzle.image)
                },
                onChangePicture: {
                    // Keep the current picture preselected on the start card.
                    selectedPuzzleImage = puzzle.image
                    model.workshop.resetPuzzle()
                }
            )
        } else {
            startPuzzleCard
        }
    }

    private var startPuzzleCard: some View {
        VStack(spacing: 12) {
            Text("Puzzle")
                .scaledFont(22, weight: .heavy, design: .rounded)
                .foregroundStyle(Color.ink)
            Text("Choose a picture and put it back together, one tile at a time.")
                .scaledFont(15, weight: .semibold, design: .rounded)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Picker(String(localized: "Puzzle picture"), selection: $selectedPuzzleImage) {
                ForEach(PuzzleImage.allCases, id: \.self) { image in
                    Text(image.title).tag(image)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("puzzlePicturePicker")
            Button {
                model.haptics.button()
                model.workshop.startPuzzle(
                    gridSize: model.settings.puzzleGridSize, image: selectedPuzzleImage)
            } label: {
                Text("Start puzzle")
                    .scaledFont(18, weight: .heavy, design: .rounded)
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("startPuzzleButton")
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .card(radius: 24)
    }

    // MARK: - Canvas

    private var canvas: some View {
        Image("MosaicArena")
            .resizable()
            .aspectRatio(1, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .strokeBorder(Color.gold.opacity(0.85), lineWidth: 3)
            )
            .overlay {
                GeometryReader { geo in
                    ForEach(placements) { placement in
                        PlacedSticker(
                            placement: placement,
                            canvasSize: geo.size,
                            haptics: model.haptics,
                            onMove: { id, x, y in
                                model.workshop.move(id: id, toX: x, y: y)
                            },
                            onRemove: { id in
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    model.workshop.remove(id: id)
                                }
                            }
                        )
                    }
                }
            }
            .shadow(color: Color.ink.opacity(0.18), radius: 14, x: 0, y: 8)
            .accessibilityElement(children: .contain)
    }

    private var countLabel: some View {
        Text(String(format: String(localized: "%d stickers on the mosaic"), placements.count))
            .scaledFont(15, weight: .bold, design: .rounded)
            .foregroundStyle(Color.ink.opacity(0.65))
            .accessibilityIdentifier("workshopCount")
    }

    // MARK: - Tray

    private var tray: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your trophies")
                .scaledFont(20, weight: .heavy, design: .rounded)
                .foregroundStyle(Color.ink)

            if model.rewards.unlockedBadgeList.isEmpty {
                Text("No stickers yet. Brush your teeth once first – then you will get your first sticker!")
                    .scaledFont(15, weight: .semibold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(model.rewards.unlockedBadgeList, id: \.self) { badge in
                            trayBadge(badge)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .scrollIndicators(.hidden)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private func trayBadge(_ badge: BadgeID) -> some View {
        Button {
            model.haptics.button()
            let spot = Self.spawnSpots[placements.count % Self.spawnSpots.count]
            withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                _ = model.workshop.place(badge, atX: spot.x, y: spot.y)
            }
        } label: {
            VStack(spacing: 6) {
                BadgeMedallion(badge: badge, size: 54, ringed: true)
                Text(badge.title)
                    .scaledFont(11, weight: .bold, design: .rounded, maxScale: 1.35)
                    .foregroundStyle(Color.ink.opacity(0.7))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(width: 78)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(format: String(localized: "Add %@ sticker"), badge.title))
        .accessibilityIdentifier("tray-badge-\(badge.rawValue)")
    }

    // MARK: - Clear all

    private var clearButton: some View {
        Button {
            showClearConfirmation = true
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "trash")
                Text("Clear all")
            }
            .scaledFont(15, weight: .bold, design: .rounded)
            .foregroundStyle(Color.textAlert)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(
                Color.white.opacity(0.8),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("clearWorkshopButton")
    }
}

// MARK: - Placed sticker

/// One sticker on the canvas: drag to move, tap the small × to remove.
private struct PlacedSticker: View {
    let placement: MosaicPlacement
    let canvasSize: CGSize
    let haptics: HapticFeedback
    let onMove: (UUID, Double, Double) -> Void
    let onRemove: (UUID) -> Void

    @State private var dragTranslation: CGSize = .zero

    private let slotSize: CGFloat = 78

    var body: some View {
        ZStack(alignment: .topTrailing) {
            BadgeMedallion(badge: placement.badge, size: 54, ringed: true)
                .shadow(color: Color.ink.opacity(0.28), radius: 5, x: 0, y: 3)
                .frame(width: slotSize, height: slotSize, alignment: .center)
                .contentShape(Rectangle())
                .gesture(dragGesture)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    String(format: String(localized: "%@, sticker on the mosaic"), placement.badge.title)
                )
                .accessibilityHint("Double-tap and hold for actions: move or remove.")
                .accessibilityActions {
                    Button("Move left") { move(byX: -0.06, y: 0) }
                    Button("Move right") { move(byX: 0.06, y: 0) }
                    Button("Move up") { move(byX: 0, y: -0.06) }
                    Button("Move down") { move(byX: 0, y: 0.06) }
                    Button("Remove") { onRemove(placement.id) }
                }

            Button {
                haptics.button()
                onRemove(placement.id)
            } label: {
                Image(systemName: "xmark")
                    .scaledFont(9, weight: .heavy)
                    .foregroundStyle(Color.white)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(Color.terracottaDeep))
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.85), lineWidth: 1.2))
                    // Apple HIG minimum touch target (44 pt) for small fingers (#9).
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove sticker")
        }
        .frame(width: slotSize, height: slotSize)
        .position(
            x: placement.x * canvasSize.width + dragTranslation.width,
            y: placement.y * canvasSize.height + dragTranslation.height
        )
        .zIndex(dragTranslation == .zero ? 0 : 1)
    }

    private func move(byX dx: Double, y dy: Double) {
        haptics.button()
        onMove(placement.id, placement.x + dx, placement.y + dy)
    }

    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                dragTranslation = value.translation
            }
            .onEnded { value in
                let moved = abs(value.translation.width) > 2 || abs(value.translation.height) > 2
                if moved {
                    let newX =
                        (placement.x * canvasSize.width + value.translation.width)
                        / max(1, canvasSize.width)
                    let newY =
                        (placement.y * canvasSize.height + value.translation.height)
                        / max(1, canvasSize.height)
                    haptics.button()
                    onMove(placement.id, newX, newY)
                }
                dragTranslation = .zero
            }
    }
}
