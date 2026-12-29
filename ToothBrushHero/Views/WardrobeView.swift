import BrushCore
import SwiftUI

/// "Milos Garderobe": unlockable Roman gear for Milo in three slots
/// (headgear, cloak, extra). Selecting an unlocked item updates the preview
/// and is persisted immediately.
struct WardrobeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(spacing: 16) {
                    previewCard
                    headSection
                    backSection
                    extraSection
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .navigationTitle("Milo's wardrobe")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - Preview

    private var previewCard: some View {
        VStack(spacing: 6) {
            ToothMascot(mood: .proud, size: 140, outfit: model.wardrobe.outfit)
            Text(model.wardrobe.outfit.summary)
                .scaledFont(13, weight: .bold, design: .rounded, maxScale: 1.5)
                .foregroundStyle(Color.textSecondary)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.8)
                .accessibilityIdentifier("wardrobeSelection")
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .card(radius: 28)
    }

    // MARK: - Sections

    private var headSection: some View {
        gearSection(title: String(localized: "Head"), icon: "crown.fill") {
            ForEach(Headgear.allCases, id: \.self) { gear in
                headCard(gear)
            }
        }
    }

    private var backSection: some View {
        gearSection(title: String(localized: "Cape"), icon: "flag.fill") {
            ForEach(Backgear.allCases, id: \.self) { gear in
                backCard(gear)
            }
        }
    }

    private var extraSection: some View {
        gearSection(title: String(localized: "Extra"), icon: "star.fill") {
            ForEach(ExtraGear.allCases, id: \.self) { gear in
                extraCard(gear)
            }
        }
    }

    private func gearSection<Content: View>(
        title: String,
        icon: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(Typography.fixed(size: 15, weight: .bold))
                    .foregroundStyle(Color.terracotta)
                Text(title)
                    .scaledFont(20, weight: .heavy, design: .rounded)
                    .foregroundStyle(Color.ink)
            }
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 8) {
                    content()
                }
                .padding(.vertical, 2)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Cards

    private func headCard(_ gear: Headgear) -> some View {
        var preview = model.wardrobe.outfit
        preview.head = gear
        return gearCard(
            id: "wardrobeItem-head-\(gear.rawValue)",
            name: gear.displayName,
            requirement: gear.requirementText,
            unlocked: gear.isUnlocked(by: model.rewards.state),
            selected: model.wardrobe.outfit.head == gear,
            preview: preview
        ) {
            _ = model.wardrobe.selectHeadgear(gear)
        }
    }

    private func backCard(_ gear: Backgear) -> some View {
        var preview = model.wardrobe.outfit
        preview.back = gear
        return gearCard(
            id: "wardrobeItem-back-\(gear.rawValue)",
            name: gear.displayName,
            requirement: gear.requirementText,
            unlocked: gear.isUnlocked(by: model.rewards.state),
            selected: model.wardrobe.outfit.back == gear,
            preview: preview
        ) {
            _ = model.wardrobe.selectBackgear(gear)
        }
    }

    private func extraCard(_ gear: ExtraGear) -> some View {
        var preview = model.wardrobe.outfit
        preview.extra = gear
        return gearCard(
            id: "wardrobeItem-extra-\(gear.rawValue)",
            name: gear.displayName,
            requirement: gear.requirementText,
            unlocked: gear.isUnlocked(by: model.rewards.state),
            selected: model.wardrobe.outfit.extra == gear,
            preview: preview
        ) {
            _ = model.wardrobe.selectExtragear(gear)
        }
    }

    private func gearCard(
        id: String,
        name: String,
        requirement: String?,
        unlocked: Bool,
        selected: Bool,
        preview: MiloOutfit,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            model.haptics.button()
            action()
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .topTrailing) {
                    ToothMascot(mood: .happy, size: 50, outfit: preview, animated: false)
                        .opacity(unlocked ? 1 : 0.4)
                        .frame(width: 62, height: 62)
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(Typography.fixed(size: 18, weight: .bold))
                            .foregroundStyle(Color.white, Color.gold)
                            .offset(x: 3, y: -2)
                    } else if !unlocked {
                        Image(systemName: "lock.fill")
                            .font(Typography.fixed(size: 10, weight: .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(Color.textSecondary))
                            .offset(x: 3, y: -2)
                    }
                }
                .frame(width: 64, height: 62)

                Text(name)
                    .scaledFont(12, weight: .heavy, design: .rounded, maxScale: 1.35)
                    .foregroundStyle(unlocked ? Color.ink : Color.textTertiary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.75)

                Text(statusText(requirement: requirement, unlocked: unlocked, selected: selected))
                    .scaledFont(9.5, weight: .semibold, design: .rounded, maxScale: 1.35)
                    .foregroundStyle(unlocked ? Color.textSecondary : Color.textTertiary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 8)
            .frame(width: 84)
            .frame(minHeight: 128, alignment: .top)
            .background(
                Color.white.opacity(selected ? 1 : (unlocked ? 0.85 : 0.5)),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(selected ? Color.gold : Color.clear, lineWidth: 3)
            )
            .shadow(color: Color.ink.opacity(unlocked ? 0.07 : 0.03), radius: 8, x: 0, y: 4)
        }
        .buttonStyle(.plain)
        .disabled(!unlocked)
        .accessibilityIdentifier(id)
        .accessibilityHint(unlocked ? "" : (requirement ?? ""))
        .accessibilityLabel(
            String(
                format: String(localized: "%@%@%@"),
                name,
                unlocked ? "" : String(localized: ", locked"),
                selected ? String(localized: ", equipped") : ""
            )
        )
    }

    private func statusText(requirement: String?, unlocked: Bool, selected: Bool) -> String {
        if !unlocked {
            return requirement ?? String(localized: "Locked")
        }
        return selected ? String(localized: "Equipped") : String(localized: "Tap")
    }

    // MARK: - Footer

    private var footer: some View {
        Text("More brushing days and trophies unlock new items for Milo.")
            .scaledFont(12, weight: .semibold, design: .rounded)
            .foregroundStyle(Color.textSecondary)
            .multilineTextAlignment(.center)
            .padding(.top, 2)
    }
}
