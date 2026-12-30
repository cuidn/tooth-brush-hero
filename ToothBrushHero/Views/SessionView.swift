import BrushCore
import Foundation
import SwiftUI
import UIKit

/// The brushing screen: timer ring, current zone, mouth map, pause overlay
/// and (once finished) the celebration.
///
/// All timing and side effects live in `SessionOrchestrator` (#17); this view
/// only renders the published snapshot and forwards user intents. It is
/// split into small subviews so only the parts whose inputs changed are
/// re-evaluated, and the ticking is stopped while paused/finished (#11).
struct SessionView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.appReduceMotion) private var reduceMotion

    @StateObject private var orchestrator: SessionOrchestrator

    init(
        schedule: BrushSchedule,
        restoring: ActiveSessionRecord? = nil,
        clock: AppClock,
        speech: SpeechAnnouncing,
        audio: AudioPlaying,
        haptics: HapticFeedback,
        onActiveSessionChanged: ((ActiveSessionRecord?) -> Void)? = nil,
        completeSession: @escaping (Date) -> CompletionReward
    ) {
        _orchestrator = StateObject(
            wrappedValue: SessionOrchestrator(
                schedule: schedule,
                restoring: restoring,
                clock: clock,
                speech: speech,
                audio: audio,
                haptics: haptics,
                onActiveSessionChanged: onActiveSessionChanged,
                completeSession: completeSession
            )
        )
    }

    var body: some View {
        ZStack {
            if let reward = orchestrator.reward {
                CelebrationView(reward: reward, gateCount: orchestrator.schedule.count) {
                    orchestrator.quit()
                }
            } else {
                sessionContent
            }
        }
        // Ticking runs only while the session is running: the task is
        // cancelled and restarted whenever the state changes, and stops for
        // paused, finished and restored-paused sessions (#11).
        .task(id: orchestrator.snapshot.state) {
            guard orchestrator.snapshot.state == .running else { return }
            while !Task.isCancelled {
                orchestrator.tick()
                try? await Task.sleep(nanoseconds: 200_000_000)
            }
        }
        .onAppear {
            orchestrator.onDismiss = { dismiss() }
            orchestrator.start()
            applyIdleTimer()
        }
        .onChange(of: orchestrator.snapshot.state) { _, _ in
            applyIdleTimer()
        }
        .onChange(of: orchestrator.reward) { _, _ in
            applyIdleTimer()
        }
        .onChange(of: scenePhase) { _, phase in
            // Brushing continues while the Control Center, a system alert or
            // the lock-screen overlay only makes the scene inactive (#1).
            // Only really leaving the app (background) pauses the session,
            // saves it and releases the audio session (#8, #15).
            if phase == .background {
                orchestrator.applicationDidEnterBackground()
            }
            applyIdleTimer()
        }
        .onDisappear {
            orchestrator.stop()
            UIApplication.shared.isIdleTimerDisabled = false
        }
        // The timer/ring is a fixed game HUD. Capping Dynamic Type at
        // xxxLarge keeps the 286 pt ring from clipping on small phones while
        // still scaling the text noticeably (#9).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .interactiveDismissDisabled()
        .preferredColorScheme(.light)
    }

    /// Keeps the screen awake while brushing (and during the celebration) so
    /// the iOS idle timer cannot lock the phone in the middle of a session.
    /// Re-enabled on pause, finish, background and every exit path (#1).
    private func applyIdleTimer() {
        let inForeground = scenePhase != .background
        let keepAwake =
            inForeground
            && (orchestrator.snapshot.state == .running || orchestrator.reward != nil)
        if UIApplication.shared.isIdleTimerDisabled != keepAwake {
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
    }

    // MARK: - Session content

    private var sessionContent: some View {
        ZStack {
            AppBackground()

            VStack(spacing: 10) {
                SessionHeaderView(schedule: orchestrator.schedule) {
                    model.haptics.button()
                    orchestrator.pause()
                }
                Spacer(minLength: 0)
                SurfaceGuideView(
                    zoneName: orchestrator.snapshot.zone.id.displayName,
                    surfaces: orchestrator.snapshot.zone.id.surfaces,
                    activeIndex: orchestrator.snapshot.surfaceIndex
                )
                ShrinkableRingSlot {
                    SessionRingSection(
                        state: orchestrator.snapshot.state,
                        remaining: orchestrator.snapshot.remaining,
                        zoneName: orchestrator.snapshot.zone.id.displayName,
                        surfaceName: orchestrator.snapshot.surface.displayName,
                        gateText: String(
                            Strings.gateProgress(battle.activeGateNumber, total: battle.gateCount)
                        ),
                        outfit: model.wardrobe.outfit,
                        isPaused: orchestrator.snapshot.state != .running,
                        progress: { orchestrator.progressNow() }
                    )
                }
                SessionZoneBarView(
                    zoneCount: orchestrator.schedule.count,
                    state: orchestrator.snapshot.state,
                    activeIndex: orchestrator.snapshot.zoneIndex
                )
                MouthMap(
                    zoneIDs: orchestrator.schedule.zones.map(\.id),
                    activeZoneID: orchestrator.snapshot.zone.id,
                    completedZoneIDs: completedZoneIDs,
                    activeZoneProgress: orchestrator.snapshot.zoneProgress
                )
                MosaicFrieze(
                    gateCount: battle.gateCount,
                    conqueredCount: battle.conqueredCount,
                    activeGateIndex: battle.activeGateIndex,
                    activeProgress: battle.activeGateProgress
                )
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 22)
            .padding(.top, 6)
            .padding(.bottom, 10)

            if orchestrator.snapshot.state == .paused {
                SessionPauseOverlayView(
                    outfit: model.wardrobe.outfit,
                    elapsed: orchestrator.liveElapsed,
                    total: orchestrator.schedule.totalDuration,
                    reduceMotion: reduceMotion,
                    onResume: {
                        model.haptics.button()
                        orchestrator.resume()
                    },
                    onQuit: { orchestrator.quit() }
                )
            }
        }
        .overlay(alignment: .center) {
            if let banner = orchestrator.banner {
                BattleBanner(text: banner.text, icon: banner.icon)
                    .allowsHitTesting(false)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .move(edge: .top).combined(with: .opacity)
                    )
            }
        }
        .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.8), value: orchestrator.banner?.id)
    }

    private var battle: BattleProgress {
        BattleProgress(snapshot: orchestrator.snapshot)
    }

    private var completedZoneIDs: Set<ZoneID> {
        let snapshot = orchestrator.snapshot
        if snapshot.state == .finished {
            return Set(orchestrator.schedule.zones.map(\.id))
        }
        return Set(orchestrator.schedule.zones.prefix(snapshot.zoneIndex).map(\.id))
    }
}

// MARK: - Header

/// Title and pause button; only depends on the schedule, not on the timer.
private struct SessionHeaderView: View {
    let schedule: BrushSchedule
    let onPause: () -> Void

    var body: some View {
        HStack {
            Button {
                onPause()
            } label: {
                Image(systemName: "pause.fill")
                    .font(Typography.fixed(size: 20, weight: .heavy))
                    .foregroundStyle(Color.ink)
                    .frame(width: 52, height: 52)
                    .background(Color.white, in: Circle())
                    .shadow(color: Color.ink.opacity(0.08), radius: 8, x: 0, y: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Pause")
            .accessibilityIdentifier("pauseButton")

            Spacer()

            VStack(spacing: 2) {
                Text(Strings.battleTitle)
                    .scaledFont(20, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
                Text(Strings.battleSubtitle(for: schedule))
                    .scaledFont(13, weight: .semibold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Spacer()

            // Keeps the title centered opposite the pause button.
            Color.clear
                .frame(width: 52, height: 52)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Ring section

/// The timer ring plus mascot/countdown/zone text. The ring itself uses its
/// own `TimelineView`, while the text only changes when the orchestrator
/// publishes a new displayed second (#11). VoiceOver sees this as one
/// element with the remaining time as its value (#9).
/// A flexible slot for the 286 pt timer ring (#39). On a tall screen the ring keeps its
/// full size; on a short one (small iPhone, larger text) the slot gets less height and
/// the ring is scaled down to fit, so the mosaic below the mouth map keeps its room.
private struct ShrinkableRingSlot<Content: View>: View {
    private static var nominal: CGFloat { 286 }
    private static var minimumScale: CGFloat { 0.5 }
    /// Even with room to spare the ring stays a little smaller than its 286 pt design size,
    /// so its glow keeps clear of the zone bar below and the surface chips above.
    private static var maximumHeight: CGFloat { 262 }
    /// Empty margin kept inside the slot above and below the ring.
    private static var breathingRoom: CGFloat { 6 }

    @ViewBuilder let content: Content

    var body: some View {
        GeometryReader { geometry in
            let available = geometry.size.height - 2 * Self.breathingRoom
            let scale = min(1, max(Self.minimumScale, available / Self.nominal))
            content
                .frame(width: Self.nominal, height: Self.nominal)
                .scaleEffect(scale)
                .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .frame(
            minHeight: Self.nominal * Self.minimumScale,
            idealHeight: Self.maximumHeight,
            maxHeight: Self.maximumHeight
        )
        .layoutPriority(-1)
    }
}

private struct SessionRingSection: View {
    let state: SessionState
    let remaining: TimeInterval
    let zoneName: String
    let surfaceName: String
    let gateText: String
    let outfit: MiloOutfit
    let isPaused: Bool
    let progress: () -> Double

    var body: some View {
        ZStack {
            LiveProgressRing(isPaused: isPaused, progress: progress)
                .frame(width: 286, height: 286)

            VStack(spacing: 0) {
                ToothMascot(
                    mood: state == .running ? .brushing : .happy,
                    size: 86,
                    outfit: outfit
                )
                Text(formattedTime(remaining))
                    .scaledFont(50, weight: .heavy, design: .rounded, relativeTo: .largeTitle, maxScale: 1.35)
                    .monospacedDigit()
                    .foregroundStyle(Color.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(zoneName)
                    .scaledFont(20, weight: .bold, design: .rounded, maxScale: 1.35)
                    .foregroundStyle(Color.terracottaDeep)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Text(gateText)
                    .scaledFont(13, weight: .semibold, design: .rounded, maxScale: 1.35)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(width: 286, height: 286)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Brushing timer")
        .accessibilityValue(
            String(
                format: String(localized: "Time left %@. %@. %@."),
                formattedTime(remaining),
                "\(zoneName), \(surfaceName)",
                gateText
            )
        )
        .accessibilityAddTraits(.updatesFrequently)
        .accessibilityIdentifier("timerRing")
    }

    private func formattedTime(_ remaining: TimeInterval) -> String {
        let total = max(0, Int(remaining.rounded(.up)))
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

// MARK: - Surface guide (#6)

/// Which surface of the current area to brush: outside, inside, chewing
/// surfaces, with a one-line technique hint. One accessibility element: the
/// label is the current surface, the value the technique hint.
private struct SurfaceGuideView: View {
    let zoneName: String
    let surfaces: [BrushSurface]
    let activeIndex: Int

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                SurfaceIllustration(surface: current)
                    .accessibilityHidden(true)
                Text(Strings.brushingCue(zone: zoneName, surface: current.displayName))
                    .scaledFont(19, weight: .heavy, design: .rounded, maxScale: 1.3)
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                ForEach(Array(surfaces.enumerated()), id: \.offset) { index, surface in
                    chip(surface, state: index == activeIndex ? .active : (index < activeIndex ? .done : .todo))
                }
            }
            Text(current.hint)
                .scaledFont(14, weight: .semibold, design: .rounded, maxScale: 1.3)
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Strings.brushingCue(zone: zoneName, surface: current.displayName))
        .accessibilityValue(current.hint)
        .accessibilityIdentifier("surfaceGuide")
    }

    private var current: BrushSurface {
        surfaces[min(max(0, activeIndex), surfaces.count - 1)]
    }

    private enum ChipState { case todo, active, done }

    private func chip(_ surface: BrushSurface, state: ChipState) -> some View {
        HStack(spacing: 4) {
            Image(
                systemName: state == .done
                    ? "checkmark" : (state == .active ? "arrowtriangle.right.fill" : surface.symbol)
            )
            .font(.caption.weight(.bold))
            Text(surface.displayName)
                .scaledFont(13, weight: .bold, design: .rounded, maxScale: 1.2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .foregroundStyle(state == .active ? Color.white : Color.ink)
        .background(
            Capsule().fill(
                state == .active
                    ? Color.terracottaDeep : (state == .done ? Color.laurel.opacity(0.35) : Color.parchment)
            )
        )
    }
}

/// A toothbrush beside the selected side of a tooth. Text and the area map
/// carry the same information for children who cannot distinguish the colors.
private struct SurfaceIllustration: View {
    let surface: BrushSurface

    var body: some View {
        ZStack {
            ToothShape()
                .fill(Color.ink)
                .frame(width: 30, height: 30)
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.terracottaDeep)
                .frame(width: surface == .chewing ? 26 : 4, height: surface == .chewing ? 4 : 26)
                .offset(
                    x: surface == .outer ? -18 : (surface == .inner ? 18 : 0),
                    y: surface == .chewing ? -18 : 0)
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.terracottaDeep)
                .frame(width: surface == .chewing ? 4 : 3, height: 10)
                .offset(
                    x: surface == .outer ? -18 : (surface == .inner ? 18 : 14),
                    y: surface == .chewing ? -13 : 17)
        }
        .frame(width: 48, height: 44)
    }
}

// MARK: - Zone bar

/// Thin segmented bar under the ring; depends only on the zone state.
private struct SessionZoneBarView: View {
    let zoneCount: Int
    let state: SessionState
    let activeIndex: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<max(1, zoneCount), id: \.self) { index in
                Capsule()
                    .fill(segmentColor(index))
                    .frame(height: 8)
            }
        }
        .padding(.horizontal, 4)
        .accessibilityHidden(true)
    }

    private func segmentColor(_ index: Int) -> Color {
        if state == .finished || index < activeIndex {
            return Color.laurel
        }
        if index == activeIndex {
            return Color.terracotta
        }
        return Color.terracotta.opacity(0.15)
    }
}

// MARK: - Pause overlay

/// Pause overlay with the friendly partial-progress quit summary (#8).
private struct SessionPauseOverlayView: View {
    let outfit: MiloOutfit
    let elapsed: TimeInterval
    let total: TimeInterval
    let reduceMotion: Bool
    let onResume: () -> Void
    let onQuit: () -> Void

    @State private var showQuitConfirmation = false

    var body: some View {
        ZStack {
            Color.ink.opacity(0.4)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ToothMascot(mood: .happy, size: 110, outfit: outfit)
                Text("Pause")
                    .scaledFont(34, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
                Text("Your toothbrush is waiting for you.")
                    .scaledFont(16, weight: .semibold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)

                Button {
                    onResume()
                } label: {
                    Text("Continue brushing")
                        .scaledFont(20, weight: .heavy, design: .rounded)
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("resumeButton")

                Button {
                    showQuitConfirmation = true
                } label: {
                    Text("Stop")
                        .scaledFont(17, weight: .bold, design: .rounded)
                        .foregroundStyle(Color.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("quitButton")
            }
            .padding(24)
            .frame(maxWidth: 330)
            .background(
                Color.white,
                in: RoundedRectangle(cornerRadius: 32, style: .continuous)
            )
            .shadow(color: Color.ink.opacity(0.22), radius: 30, x: 0, y: 10)
            .padding(.horizontal, 28)
        }
        .transition(.opacity)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: showQuitConfirmation)
        .confirmationDialog(
            "Really stop?",
            isPresented: $showQuitConfirmation,
            titleVisibility: .visible
        ) {
            Button("Stop brushing", role: .destructive) {
                onQuit()
            }
            Button("Continue brushing", role: .cancel) {}
        } message: {
            Text(quitMessage)
        }
    }

    /// Friendly partial acknowledgement instead of "nothing is saved" (#8).
    private var quitMessage: String {
        let totalSeconds = max(0, Int(total.rounded()))
        let elapsedSeconds = min(totalSeconds, max(0, Int(elapsed.rounded())))
        guard elapsedSeconds >= 1 else {
            return String(localized: "Coins and brushing days are only awarded when you finish the round.")
        }
        return String(
            format: String(
                localized:
                    "You have already brushed %@ of %@ minutes – great! Coins and brushing days are only awarded when you finish the round."
            ),
            Self.format(elapsedSeconds),
            Self.format(totalSeconds)
        )
    }

    private static func format(_ seconds: Int) -> String {
        String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
