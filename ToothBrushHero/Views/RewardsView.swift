import BrushCore
import Foundation
import SwiftUI

/// Coin balance, streak stats, Roman trophy album and the last 14 brushing days.
struct RewardsView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private let badgeColumns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12),
    ]

    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = "EE"
        return formatter
    }()

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 18) {
                    coinsCard
                    statsRow
                    workshopCard
                    badgesSection
                    daysSection
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 30)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Rewards")
        .navigationBarTitleDisplayMode(dynamicTypeSize.isAccessibilitySize ? .inline : .large)
    }

    // MARK: - Coins

    private var coinsCard: some View {
        HStack(spacing: 16) {
            RomanCoin(size: 78)
            VStack(alignment: .leading, spacing: 0) {
                Text("\(model.coins)")
                    .scaledFont(46, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
                    .accessibilityIdentifier("rewardsCoinTotal")
                Text(Strings.coinLabel(model.coins))
                    .scaledFont(16, weight: .bold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)
            }
            Spacer(minLength: 0)
            ToothMascot(mood: .proud, size: 84, outfit: model.outfit)
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .card(radius: 26)
    }

    // MARK: - Stats

    private var statsRow: some View {
        HStack(spacing: 12) {
            RewardStatCard(
                icon: "flame.fill",
                tint: Color.bronze,
                title: String(localized: "Days in a row"),
                value: model.activeStreak
            )
            RewardStatCard(
                icon: "crown.fill",
                tint: Color.gold,
                title: String(localized: "Record"),
                value: model.bestStreak
            )
        }
    }

    // MARK: - Mosaic workshop

    private var workshopCard: some View {
        NavigationLink {
            MosaicWorkshopView()
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .fill(Color.gold.opacity(0.18))
                        .frame(width: 52, height: 52)
                    Image(systemName: "square.grid.3x3.fill")
                        .scaledFont(21, weight: .bold)
                        .foregroundStyle(Color.terracotta)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Mosaic workshop")
                        .scaledFont(19, weight: .heavy, design: .rounded)
                        .foregroundStyle(Color.ink)
                    Text("Design your Roman mosaic with your trophies.")
                        .scaledFont(13, weight: .semibold, design: .rounded)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .scaledFont(15, weight: .bold)
                    .foregroundStyle(Color.textTertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card(radius: 24)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("workshopButton")
    }

    // MARK: - Badges

    private var badgesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your trophies")
                    .scaledFont(22, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
                Spacer()
                Text("\(model.progress.rewards.unlockedBadges.count) / \(BadgeID.allCases.count)")
                    .scaledFont(14, weight: .bold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)
                    .accessibilityIdentifier("badgeCount")
            }
            LazyVGrid(columns: badgeColumns, spacing: 12) {
                ForEach(BadgeID.allCases, id: \.self) { badge in
                    BadgeCard(
                        badge: badge,
                        unlocked: model.progress.rewards.unlockedBadges.contains(badge)
                    )
                }
            }
        }
    }

    // MARK: - Brushing days

    private var daysSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your brushing days")
                .scaledFont(22, weight: .heavy, design: .rounded)
                .foregroundStyle(Color.ink)
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7),
                spacing: 8
            ) {
                ForEach(Array(last14.enumerated()), id: \.offset) { _, item in
                    DayCell(
                        day: item.day,
                        morningDone: RewardEngine.isSlotDone(
                            .morning,
                            on: item.day,
                            state: model.progress.rewards
                        ),
                        eveningDone: RewardEngine.isSlotDone(
                            .evening,
                            on: item.day,
                            state: model.progress.rewards
                        ),
                        isToday: model.calendar.isDateInToday(item.date),
                        weekday: Self.weekdayFormatter.string(from: item.date)
                    )
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 24)
    }

    private var last14: [(day: DayKey, date: Date)] {
        RewardEngine.recentDays(endingAt: Date(), count: 14, calendar: model.calendar)
    }
}

// MARK: - Badge card

private struct BadgeCard: View {
    let badge: BadgeID
    let unlocked: Bool

    var body: some View {
        VStack(spacing: 8) {
            BadgeMedallion(badge: badge, unlocked: unlocked, size: 66, ringed: true)
            Text(badge.title)
                .scaledFont(16, weight: .heavy, design: .rounded)
                .foregroundStyle(unlocked ? Color.ink : Color.textTertiary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
            Text(badge.detail)
                .scaledFont(12, weight: .semibold, design: .rounded)
                .foregroundStyle(unlocked ? Color.textSecondary : Color.textTertiary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .padding(.vertical, 14)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 168, alignment: .top)
        .background(
            Color.white.opacity(unlocked ? 1 : 0.62),
            in: RoundedRectangle(cornerRadius: 22, style: .continuous)
        )
        .shadow(color: Color.ink.opacity(unlocked ? 0.07 : 0.03), radius: 10, x: 0, y: 5)
        .accessibilityIdentifier("badge-\(badge.rawValue)")
    }
}

// MARK: - Day cell

private struct DayCell: View {
    let day: DayKey
    let morningDone: Bool
    let eveningDone: Bool
    let isToday: Bool
    let weekday: String

    var body: some View {
        VStack(spacing: 5) {
            Text(weekday)
                .scaledFont(10, weight: .bold, design: .rounded)
                .foregroundStyle(Color.textTertiary)
            HStack(spacing: 5) {
                slotDot(done: morningDone, color: Color.gold)
                slotDot(done: eveningDone, color: Color.imperialPurple)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
            .overlay(
                Capsule()
                    .strokeBorder(isToday ? Color.terracotta : Color.clear, lineWidth: 2)
            )
            Text("\(day.day)")
                .scaledFont(11, weight: .bold, design: .rounded)
                .foregroundStyle(Color.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("day-\(day.year)-\(day.month)-\(day.day)")
    }

    private func slotDot(done: Bool, color: Color) -> some View {
        Circle()
            .fill(done ? color : Color.terracotta.opacity(0.12))
            .frame(width: 12, height: 12)
    }

    private var accessibilityText: String {
        let morning = morningDone ? String(localized: "mornings done") : String(localized: "mornings open")
        let evening = eveningDone ? String(localized: "evenings done") : String(localized: "evenings open")
        return String(format: String(localized: "%@, day %d: %@, %@"), weekday, day.day, morning, evening)
    }
}

private struct RewardStatCard: View {
    let icon: String
    let tint: Color
    let title: String
    let value: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                Text(title)
                    .scaledFont(13, weight: .bold, design: .rounded)
                    .foregroundStyle(Color.textSecondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            Text("\(value)")
                .scaledFont(34, weight: .heavy, design: .rounded)
                .foregroundStyle(Color.ink)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(radius: 22)
    }

}

#Preview("Reward stat") {
    RewardStatCard(icon: "flame.fill", tint: .bronze, title: "Days in a row", value: 3).padding()
}
