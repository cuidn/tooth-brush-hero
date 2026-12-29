import BrushCore
import SwiftUI

/// Full-screen celebration shown after a finished session: confetti, Milo,
/// the earned coin, streak and any newly unlocked trophy.
struct CelebrationView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appReduceMotion) private var reduceMotion
    let reward: CompletionReward
    /// Number of gates of the finished session (4 or 6) – the completed
    /// mosaic frieze is shown below the reward pills.
    let gateCount: Int
    let onContinue: () -> Void

    @State private var appeared = false
    @State private var showContinueButton = false

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [Color.imperialPurple, Color.terracotta],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            TriumphArch()
                .offset(y: -160)
                .allowsHitTesting(false)

            ConfettiView(duration: 8)
                .ignoresSafeArea()
                .allowsHitTesting(false)

            VStack(spacing: 12) {
                Spacer(minLength: 6)

                ToothMascot(mood: .celebrating, size: 190, outfit: model.wardrobe.outfit)
                    .scaleEffect(reduceMotion ? 1 : (appeared ? 1 : 0.5))
                    .rotationEffect(.degrees(reduceMotion ? 0 : (appeared ? 0 : -10)))

                Text(Strings.celebrationTitle)
                    .scaledFont(40, weight: .heavy, design: .rounded, maxScale: 1.5)
                    .foregroundStyle(Color.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .shadow(color: Color.ink.opacity(0.18), radius: 5, x: 0, y: 3)
                    .accessibilityIdentifier("celebrationTitle")

                Text(Strings.celebrationSubtitle)
                    .scaledFont(21, weight: .bold, design: .rounded)
                    .foregroundStyle(Color.white.opacity(0.92))
                    .accessibilityIdentifier("triumphText")

                rewardPills
                    .padding(.top, 4)

                if reward.isRewardCapped {
                    cappedCard
                } else if reward.streakWasReset {
                    streakNoticeCard(
                        text: Strings.streakResetMessage(bestStreak: reward.bestStreak),
                        icon: "flag.fill",
                        identifier: "streakResetMessage"
                    )
                } else if reward.isStreakForgiven {
                    streakNoticeCard(
                        text: Strings.streakFreezeMessage,
                        icon: "shield.lefthalf.filled",
                        identifier: "streakFreezeMessage"
                    )
                }

                if model.settings.rebrushReminder {
                    streakNoticeCard(
                        text: Strings.rebrushReminder,
                        icon: "heart.fill",
                        identifier: "rebrushReminder"
                    )
                }

                finishedMosaic

                if !reward.newBadges.isEmpty {
                    newBadgeCard
                }

                Spacer(minLength: 0)

                if showContinueButton {
                    Button {
                        model.haptics.button()
                        onContinue()
                    } label: {
                        Text(Strings.continueButton)
                            .scaledFont(22, weight: .heavy, design: .rounded)
                    }
                    .buttonStyle(PrimaryButtonStyle(color: Color.laurel))
                    .accessibilityIdentifier("continueButton")
                    .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
                } else {
                    Color.clear
                        .frame(height: 64)
                }
            }
            .padding(.horizontal, 26)
            .padding(.bottom, 22)
        }
        .task {
            if reduceMotion {
                appeared = true
            } else {
                withAnimation(.spring(response: 0.55, dampingFraction: 0.62)) {
                    appeared = true
                }
            }
            // Let the celebration animation play (3 s; shorter in UI-test fast mode)
            // before offering "Continue".
            try? await Task.sleep(nanoseconds: UInt64(model.celebrationDelay * 1_000_000_000))
            if reduceMotion {
                showContinueButton = true
            } else {
                withAnimation(.spring(response: 0.35, dampingFraction: 0.75)) {
                    showContinueButton = true
                }
            }
        }
        // The celebration is a fixed composition; clamp Dynamic Type so the
        // mascot/title/pills/continue button cannot clip (#9).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    // MARK: - Reward pills

    private var rewardPills: some View {
        HStack(spacing: 10) {
            if !reward.isRewardCapped {
                pill(
                    leading: AnyView(RomanCoin(size: 24, showsLettering: false)),
                    text: String(format: String(localized: "+%d coin"), reward.coinsEarned),
                    identifier: "celebrationCoins"
                )
            }
            pill(
                leading: AnyView(
                    Image(systemName: "flame.fill")
                        .scaledFont(17, weight: .bold)
                        .foregroundStyle(Color.terracotta)
                ),
                text: Strings.streakDays(reward.currentStreak),
                identifier: "celebrationStreak"
            )
        }
    }

    /// Explains why the third session of a day gave no coin (#2).
    private var cappedCard: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "checkmark.seal.fill")
                .font(Typography.fixed(size: 20, weight: .bold))
                .foregroundStyle(Color.laurel)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(Strings.rewardCappedTitle)
                    .scaledFont(16, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
                    .accessibilityIdentifier("rewardCappedMessage")
                Text(Strings.rewardCappedDetail)
                    .scaledFont(13, weight: .semibold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: 330)
        .background(
            Color.white.opacity(0.96),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
        .shadow(color: Color.ink.opacity(0.14), radius: 10, x: 0, y: 5)
    }

    /// Encouragement for a forgiven or restarted streak (#6).
    private func streakNoticeCard(text: String, icon: String, identifier: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .scaledFont(15, weight: .bold)
                .foregroundStyle(Color.gold)
                .accessibilityHidden(true)
            Text(text)
                .scaledFont(14, weight: .bold, design: .rounded)
                .foregroundStyle(Color.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(
            Color.white.opacity(0.96),
            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
        )
        .shadow(color: Color.ink.opacity(0.12), radius: 8, x: 0, y: 4)
    }

    private func pill(leading: AnyView, text: String, identifier: String) -> some View {
        HStack(spacing: 8) {
            leading
            Text(text)
                .scaledFont(15, weight: .heavy, design: .rounded)
                .foregroundStyle(Color.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .accessibilityIdentifier(identifier)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color.white, in: Capsule())
        .shadow(color: Color.ink.opacity(0.12), radius: 8, x: 0, y: 4)
    }

    // MARK: - Finished mosaic

    private var finishedMosaic: some View {
        VStack(spacing: 6) {
            Text("Your mosaic is complete!")
                .scaledFont(14, weight: .heavy, design: .rounded)
                .foregroundStyle(Color.white.opacity(0.92))
            MosaicFrieze(gateCount: gateCount, conqueredCount: gateCount)
        }
        .padding(.top, 2)
    }

    // MARK: - New trophy

    private var newBadgeCard: some View {
        let firstBadge = reward.newBadges[0]
        let names = reward.newBadges.map(\.title).joined(separator: " & ")
        return HStack(spacing: 12) {
            BadgeMedallion(badge: firstBadge, size: 50)
            VStack(alignment: .leading, spacing: 2) {
                Text("New trophy!")
                    .scaledFont(12, weight: .bold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)
                Text(names)
                    .scaledFont(18, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .accessibilityIdentifier("newBadgeLabel")
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(
            Color.white.opacity(0.96),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .shadow(color: Color.ink.opacity(0.15), radius: 12, x: 0, y: 6)
    }
}
