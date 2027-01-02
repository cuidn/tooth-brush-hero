import BrushCore
import SwiftUI
import UIKit

/// The tile puzzle (#44): rebuild the puzzle picture by selecting a tray tile
/// and then tapping its slot. `PuzzleState` owns the rules; this view only
/// renders the board/tray and forwards placement intents.
struct PuzzleView: View {
    let puzzle: PuzzleState
    let haptics: HapticFeedback
    let onPlace: (Int, Int) -> Bool
    let onNewPuzzle: () -> Void
    let onChangePicture: () -> Void

    @State private var selectedPiece: Int?
    @State private var pendingAction: DiscardingAction?
    @State private var showReference = false

    /// Actions that throw away the tiles already placed and so ask first.
    private enum DiscardingAction: Identifiable {
        case restart
        case changePicture

        var id: Self { self }

        var title: String {
            switch self {
            case .restart: String(localized: "Restart this puzzle?")
            case .changePicture: String(localized: "Change the picture?")
            }
        }

        var confirmTitle: String {
            switch self {
            case .restart: String(localized: "Restart")
            case .changePicture: String(localized: "Choose another picture")
            }
        }

        var message: String {
            switch self {
            case .restart: String(localized: "The tiles you placed will be shuffled back into the tray.")
            case .changePicture: String(localized: "The tiles you placed will be taken off the board.")
            }
        }
    }

    /// Pre-cut tiles for the current picture and grid, shared by the board and tray.
    private var tiles: [UIImage] {
        PuzzleTileCache.shared(for: puzzle.image)?.tiles(gridSize: puzzle.gridSize) ?? []
    }

    var body: some View {
        VStack(spacing: 14) {
            reference
            instruction
            board
            if puzzle.isComplete {
                completionCard
            } else {
                tray
                restartButton
                changePictureButton
            }
        }
        .confirmationDialog(
            pendingAction?.title ?? "",
            isPresented: Binding(
                get: { pendingAction != nil },
                set: { if !$0 { pendingAction = nil } }),
            titleVisibility: .visible,
            presenting: pendingAction
        ) { action in
            Button(action.confirmTitle, role: .destructive) {
                haptics.button()
                perform(action)
            }
            Button("Cancel", role: .cancel) {}
        } message: { action in
            Text(action.message)
        }
        .onChange(of: puzzle) { _, _ in
            selectedPiece = nil
        }
        .onChange(of: puzzle.isComplete) { _, complete in
            guard complete else { return }
            UIAccessibility.post(
                notification: .announcement,
                argument: puzzle.image.completionAnnouncement)
        }
    }

    // MARK: - Reference and instructions

    /// The small reference picture; tapping it opens a zoomable full-screen view.
    private var reference: some View {
        VStack(spacing: 6) {
            Button {
                haptics.button()
                showReference = true
            } label: {
                Image(puzzle.image.assetName)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(1, contentMode: .fit)
                    .frame(width: 76, height: 76)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.gold.opacity(0.85), lineWidth: 2)
                    )
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "plus.magnifyingglass")
                            .font(Typography.fixed(size: 13, weight: .bold))
                            .foregroundStyle(Color.ink)
                            .frame(width: 26, height: 26)
                            .background(Color.gold, in: Circle())
                            .offset(x: 6, y: 6)
                            .accessibilityHidden(true)
                    }
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(
                String(format: String(localized: "Reference image: %@"), puzzle.image.title)
            )
            .accessibilityHint(String(localized: "Tap to enlarge the picture."))
            .accessibilityIdentifier("puzzleReference")
            Text(String(format: String(localized: "%d × %d"), puzzle.gridSize, puzzle.gridSize))
                .scaledFont(13, weight: .bold, design: .rounded)
                .foregroundStyle(Color.textSecondary)
        }
        .fullScreenCover(isPresented: $showReference) {
            PuzzleReferenceView(image: puzzle.image, haptics: haptics)
        }
    }

    private var instruction: some View {
        Text("Tap a tile, then tap its spot on the picture.")
            .scaledFont(14, weight: .semibold, design: .rounded)
            .foregroundStyle(Color.textSecondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - Board

    private var board: some View {
        Color.clear
            .frame(maxWidth: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                GeometryReader { geo in
                    let spacing: CGFloat = 2
                    let padding: CGFloat = 4
                    let side = min(geo.size.width, geo.size.height)
                    let tile = max(
                        1,
                        (side - padding * 2 - spacing * CGFloat(max(1, puzzle.gridSize - 1)))
                            / CGFloat(max(1, puzzle.gridSize)))
                    VStack(spacing: spacing) {
                        ForEach(0..<max(1, puzzle.gridSize), id: \.self) { row in
                            HStack(spacing: spacing) {
                                ForEach(0..<max(1, puzzle.gridSize), id: \.self) { column in
                                    let slot = row * puzzle.gridSize + column
                                    slotView(slot: slot, side: tile)
                                }
                            }
                        }
                    }
                    .padding(padding)
                    .frame(width: side, height: side)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Color.gold.opacity(0.85), lineWidth: 3)
            )
            .accessibilityElement(children: .contain)
            .accessibilityLabel(String(localized: "Puzzle board"))
            .accessibilityIdentifier("puzzleBoard")
    }

    private func slotView(slot: Int, side: CGFloat) -> some View {
        let piece = puzzle.board.indices.contains(slot) ? puzzle.board[slot] : nil
        return Button {
            place(atSlot: slot)
        } label: {
            ZStack {
                if let piece {
                    PuzzleTileImage(tile: tile(for: piece), side: side)
                } else {
                    RoundedRectangle(cornerRadius: max(2, side * 0.08), style: .continuous)
                        .fill(Color.ink.opacity(0.05))
                        .overlay(
                            RoundedRectangle(cornerRadius: max(2, side * 0.08), style: .continuous)
                                .strokeBorder(
                                    Color.terracotta.opacity(0.35),
                                    style: StrokeStyle(lineWidth: 1, dash: [3, 2])
                                )
                        )
                }
            }
            .frame(width: side, height: side)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(
            String(
                format: String(localized: "Row %d, column %d"),
                slot / max(1, puzzle.gridSize) + 1,
                slot % max(1, puzzle.gridSize) + 1)
        )
        .accessibilityValue(
            piece == nil ? String(localized: "Empty") : String(localized: "Placed")
        )
        .accessibilityHint(String(localized: "Tap to place the selected tile."))
        .accessibilityIdentifier("puzzleSlot-\(slot)")
    }

    // MARK: - Tray

    private var tray: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Puzzle tiles")
                    .scaledFont(19, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
                Spacer()
                Text("\(puzzle.tray.count)")
                    .scaledFont(13, weight: .bold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(puzzle.tray, id: \.self) { piece in
                        trayButton(piece)
                    }
                }
                .padding(.vertical, 3)
            }
            .scrollIndicators(.hidden)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 22)
    }

    private func trayButton(_ piece: Int) -> some View {
        let selected = selectedPiece == piece
        return Button {
            haptics.button()
            selectedPiece = selected ? nil : piece
        } label: {
            PuzzleTileImage(tile: tile(for: piece), side: 44)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .strokeBorder(
                            selected ? Color.terracotta : Color.gold.opacity(0.55),
                            lineWidth: selected ? 3 : 1
                        )
                )
                .padding(3)
                .background(
                    selected ? Color.gold.opacity(0.25) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 9, style: .continuous)
                )
                .frame(width: 50, height: 50)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(format: String(localized: "Tile %d"), piece + 1))
        .accessibilityValue(selected ? String(localized: "Selected") : "")
        .accessibilityHint(String(localized: "Select this tile, then tap its spot on the picture."))
        .accessibilityIdentifier("puzzlePiece-\(piece)")
    }

    // MARK: - Restart

    /// Lets the child give up on a stuck puzzle and start over, which also
    /// picks up a grid size changed in Settings. Asks first when tiles are placed.
    private var restartButton: some View {
        Button {
            request(.restart)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "arrow.counterclockwise")
                Text("Restart puzzle")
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
        .accessibilityIdentifier("restartPuzzleButton")
    }

    /// Available from the first moment, so a child who started the wrong
    /// picture does not have to place a tile or finish the puzzle first.
    private var changePictureButton: some View {
        Button {
            request(.changePicture)
        } label: {
            Text("Change picture")
                .scaledFont(15, weight: .bold, design: .rounded)
                .foregroundStyle(Color.terracottaDeep)
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("changePuzzlePictureButton")
    }

    // MARK: - Completion

    private var completionCard: some View {
        VStack(spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(Typography.fixed(size: 34, weight: .bold))
                .foregroundStyle(Color.laurel)
                .accessibilityHidden(true)
            Text("Puzzle complete!")
                .scaledFont(22, weight: .heavy, design: .rounded)
                .foregroundStyle(Color.ink)
            Text(puzzle.image.completionMessage)
                .scaledFont(15, weight: .semibold, design: .rounded)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button {
                haptics.button()
                onNewPuzzle()
            } label: {
                Text("New puzzle")
                    .scaledFont(17, weight: .heavy, design: .rounded)
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("newPuzzleButton")
            Button {
                haptics.button()
                onChangePicture()
            } label: {
                Text("Change picture")
                    .scaledFont(15, weight: .bold, design: .rounded)
                    .foregroundStyle(Color.terracottaDeep)
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("changePuzzlePictureButton")
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .card(radius: 24)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("puzzleComplete")
    }

    // MARK: - Actions

    /// Runs the action now when nothing would be lost, otherwise asks first.
    private func request(_ action: DiscardingAction) {
        if puzzle.placedCount > 0 {
            pendingAction = action
        } else {
            haptics.button()
            perform(action)
        }
    }

    private func perform(_ action: DiscardingAction) {
        switch action {
        case .restart: onNewPuzzle()
        case .changePicture: onChangePicture()
        }
    }

    private func tile(for piece: Int) -> UIImage? {
        let tiles = tiles
        return tiles.indices.contains(piece) ? tiles[piece] : nil
    }

    private func place(atSlot slot: Int) {
        guard let piece = selectedPiece else { return }
        if onPlace(piece, slot) {
            haptics.success()
            selectedPiece = nil
        } else {
            haptics.button()
        }
    }
}

// MARK: - Arena tile

/// Draws one pre-cut cell of the puzzle picture (see `PuzzleTileCache`). Falls
/// back to a plain tile if the picture could not be cut.
private struct PuzzleTileImage: View {
    let tile: UIImage?
    let side: CGFloat

    var body: some View {
        Group {
            if let tile {
                Image(uiImage: tile)
                    .resizable()
                    .interpolation(.high)
            } else {
                Color.gold.opacity(0.35)
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}
