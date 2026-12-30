import BrushCore
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let onStart: () -> Void
    /// Called when the child accepts the "Weiterputzen?" offer (#8).
    var onResume: (ActiveSessionRecord) -> Void = { _ in }
    /// Called when the child discards the saved session and starts fresh.
    var onDiscardResume: () -> Void = {}

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 18) {
                    titleRow
                    statsRow
                    if model.rewards.activeStreak == 0, model.rewards.bestStreak > 0 {
                        streakResetHint
                    }
                    if let record = model.sessionRecovery.restorableSession {
                        resumeCard(record)
                    }
                    mascotSection
                    todayPill
                    slotRow
                    wardrobeLink
                }
                .padding(.horizontal, 22)
                .padding(.top, 10)
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            bottomBar
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: - Header

    private var titleRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "building.columns.fill")
                .scaledFont(16, weight: .bold)
                .foregroundStyle(Color.terracotta)
            Text(Strings.appName)
                .scaledFont(22, weight: .heavy, design: .rounded, maxScale: 1.35)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .foregroundStyle(Color.terracottaDeep)
            Text("SPQR")
                .scaledFont(11, weight: .heavy, design: .serif)
                .foregroundStyle(Color.goldLight)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.terracottaDeep, in: Capsule())
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Stats

    private var statsRow: some View {
        HStack(spacing: 12) {
            StatPill(
                tint: Color.gold,
                title: String(localized: "Coins"),
                value: "\(model.rewards.coins)",
                valueIdentifier: "coinTotal"
            ) {
                RomanCoin(size: 42)
            }
            StatPill(
                tint: Color.terracotta,
                title: String(localized: "Days in a row"),
                value: "\(model.rewards.activeStreak)",
                valueIdentifier: "streakTotal"
            ) {
                TintedIcon(systemName: "flame.fill", tint: Color.terracotta, size: 40)
            }
        }
    }

    // MARK: - Resume offer (#8)

    /// "Weiterputzen?" card shown after a relaunch when a session in progress
    /// was saved less than two hours ago.
    private func resumeCard(_ record: ActiveSessionRecord) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "arrow.counterclockwise.circle.fill")
                    .scaledFont(24, weight: .bold)
                    .foregroundStyle(Color.terracotta)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Resume brushing?")
                        .scaledFont(19, weight: .heavy, design: .rounded)
                        .foregroundStyle(Color.ink)
                    Text(
                        String(
                            format: String(localized: "You have already brushed %@ of %@ minutes."),
                            Self.formatTime(record.elapsed), Self.formatTime(record.schedule.totalDuration))
                    )
                    .scaledFont(14, weight: .semibold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            HStack(spacing: 10) {
                Button {
                    model.haptics.button()
                    onResume(record)
                } label: {
                    Text("Continue brushing")
                        .scaledFont(17, weight: .heavy, design: .rounded)
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("resumeSessionButton")

                Button {
                    onDiscardResume()
                } label: {
                    Text("Start over")
                        .scaledFont(15, weight: .bold, design: .rounded)
                        .foregroundStyle(Color.textSecondary)
                        .padding(.horizontal, 8)
                        .frame(minHeight: 56)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("discardResumeButton")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private static func formatTime(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: - Streak reset hint (#6)

    /// Encouraging copy after a missed day reset the streak; surfaces the
    /// best streak instead of just showing 0.
    private var streakResetHint: some View {
        Text(Strings.streakResetMessage(bestStreak: model.rewards.bestStreak))
            .scaledFont(14, weight: .bold, design: .rounded)
            .foregroundStyle(Color.textAlert)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.75), in: Capsule())
            .accessibilityIdentifier("streakResetHint")
    }

    // MARK: - Mascot

    private var mascotSection: some View {
        // The helmet crest and idle bob extend above the mascot's frame.
        VStack(spacing: 30) {
            SpeechBubble(text: greeting)
            ToothMascot(
                mood: mascotMood,
                size: 190,
                outfit: model.wardrobe.outfit
            )
        }
    }

    private var mascotMood: MascotMood {
        if model.rewards.morningDoneToday && model.rewards.eveningDoneToday {
            return .proud
        }
        return model.rewards.eveningDoneToday ? .proud : .happy
    }

    /// Morning/evening aware greeting (#3).
    private var greeting: String {
        if model.rewards.morningDoneToday && model.rewards.eveningDoneToday {
            return String(localized: "Ave! Both rounds complete – great!")
        }
        if model.rewards.eveningDoneToday {
            return String(localized: "Ave! Evening round complete – great!")
        }
        if model.rewards.morningDoneToday {
            return String(localized: "The barbarians will be back tonight!")
        }
        if model.rewards.todaySessions > 0 {
            return String(
                format: String(localized: "Ave! You have already brushed %d× today."), model.rewards.todaySessions)
        }
        return Strings.homeBattleGreeting
    }

    // MARK: - Morning / evening slots (#3)

    private var slotRow: some View {
        HStack(spacing: 10) {
            slotPill(
                title: String(localized: "Morning"),
                icon: "sun.max.fill",
                done: model.rewards.morningDoneToday,
                identifier: "morningSlot"
            )
            slotPill(
                title: String(localized: "Evening"),
                icon: "moon.stars.fill",
                done: model.rewards.eveningDoneToday,
                identifier: "eveningSlot"
            )
        }
    }

    private func slotPill(title: String, icon: String, done: Bool, identifier: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(Typography.fixed(size: 14, weight: .bold))
                .foregroundStyle(done ? Color.laurel : Color.textTertiary)
            Text(title)
                .scaledFont(14, weight: .bold, design: .rounded)
                .foregroundStyle(Color.ink)
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(Typography.fixed(size: 14, weight: .bold))
                .foregroundStyle(done ? Color.laurel : Color.terracotta.opacity(0.35))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .background(Color.white.opacity(0.75), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            String(
                format: String(localized: "%@: %@"), title, done ? String(localized: "done") : String(localized: "open")
            )
        )
        .accessibilityIdentifier(identifier)
    }

    private var todayPill: some View {
        HStack(spacing: 8) {
            Image(systemName: model.rewards.todaySessions > 0 ? "checkmark.seal.fill" : "sun.max.fill")
                .foregroundStyle(model.rewards.todaySessions > 0 ? Color.laurel : Color.gold)
            Text(Strings.todayStatus(model.rewards.todaySessions))
                .scaledFont(15, weight: .bold, design: .rounded)
                .foregroundStyle(Color.ink.opacity(0.7))
                .accessibilityIdentifier("todayStatus")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.7), in: Capsule())
    }

    // MARK: - Wardrobe link

    private var wardrobeLink: some View {
        NavigationLink(value: HomeRoute.wardrobe) {
            HStack(spacing: 8) {
                Image(systemName: "hanger")
                    .scaledFont(15, weight: .bold)
                    .foregroundStyle(Color.terracotta)
                Text("Wardrobe")
                    .scaledFont(16, weight: .bold, design: .rounded)
                    .foregroundStyle(Color.ink)
                Text("\(unlockedGearCount)/\(totalGearCount)")
                    .scaledFont(13, weight: .bold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(Color.white.opacity(0.85), in: Capsule())
            .shadow(color: Color.ink.opacity(0.07), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("wardrobeButton")
    }

    private var unlockedGearCount: Int {
        GearCatalog.unlockedCount(by: model.rewards.state)
    }

    private var totalGearCount: Int {
        GearCatalog.requirements.count
    }

    // MARK: - Bottom bar

    private var bottomBar: some View {
        VStack(spacing: 12) {
            startButton
            navRow
        }
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 10)
        .background(
            LinearGradient(
                colors: [Color.white.opacity(0), Color.white.opacity(0.92), Color.white],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea(edges: .bottom)
        )
    }

    private var startButton: some View {
        Button {
            model.haptics.button()
            model.audio.activateSession()
            onStart()
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.white.opacity(0.22))
                        .frame(width: 48, height: 48)
                    Image(systemName: "play.fill")
                        .scaledFont(18, weight: .heavy)
                        .foregroundStyle(Color.white)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(Strings.startButton)
                        .scaledFont(22, weight: .heavy, design: .rounded, maxScale: 1.35)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
                        .minimumScaleFactor(0.8)
                    Text(Strings.modeSubtitle(for: model.schedule))
                        .scaledFont(14, weight: .semibold, design: .rounded, maxScale: 1.35)
                        .opacity(0.9)
                }
                Spacer(minLength: 0)
                Image(systemName: "sparkles")
                    .scaledFont(18, weight: .bold)
                    .opacity(0.9)
            }
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 84)
            .foregroundStyle(Color.white)
            .background(
                buttonGradient(colors: [Color.terracotta, Color.terracottaDeep]),
                in: RoundedRectangle(cornerRadius: 28, style: .continuous)
            )
            .shadow(color: Color.terracotta.opacity(0.35), radius: 14, x: 0, y: 8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(Strings.startButton), \(Strings.modeSubtitle(for: model.schedule))")
        .accessibilityIdentifier("startButton")
    }

    private var navRow: some View {
        HStack(spacing: 12) {
            NavPill(
                route: .rewards, symbol: "trophy.fill", title: String(localized: "Rewards"),
                tint: .gold, identifier: "rewardsButton")
            NavPill(
                route: .settings, symbol: "gearshape.fill", title: String(localized: "Parents"),
                tint: .textSecondary, identifier: "parentsButton")
        }
    }

}

private struct SpeechBubble: View {
    let text: String

    var body: some View {
        Text(text)
            .scaledFont(17, weight: .bold, design: .rounded)
            .foregroundStyle(Color.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(
                Color.white,
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .shadow(color: Color.ink.opacity(0.07), radius: 8, x: 0, y: 4)
            .accessibilityIdentifier("greetingText")
    }
}

private struct NavPill: View {
    let route: HomeRoute
    let symbol: String
    let title: String
    let tint: Color
    let identifier: String

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 8) {
                Image(systemName: symbol).foregroundStyle(tint)
                Text(title)
                    .scaledFont(16, weight: .bold, design: .rounded, maxScale: 1.35)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .foregroundStyle(Color.ink)
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .card(radius: 20, shadowOpacity: 0.07, shadowRadius: 10, shadowY: 5)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

#Preview("Navigation pill") {
    NavigationStack {
        NavPill(route: .rewards, symbol: "trophy.fill", title: "Rewards", tint: .gold, identifier: "rewardsButton")
    }
}
