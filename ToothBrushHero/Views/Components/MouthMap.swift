import BrushCore
import SwiftUI

/// A child-friendly mouth map: two rows of tooth groups. Every area is one
/// Roman gate ("Tor") guarded by a barbarian bacterium; the gate currently
/// being brushed glows and its bacterium shrinks with the zone progress,
/// conquered gates turn green with a check mark.
struct MouthMap: View {
    let zoneIDs: [ZoneID]
    let activeZoneID: ZoneID?
    let completedZoneIDs: Set<ZoneID>
    /// Progress (0...1) inside the active zone. Drives how much of the
    /// barbarian is left at the active gate.
    var activeZoneProgress: Double = 0

    private let topRow: [ZoneID] = [.obenLinks, .vorneOben, .obenRechts]
    private let bottomRow: [ZoneID] = [.untenLinks, .vorneUnten, .untenRechts]

    var body: some View {
        VStack(spacing: 10) {
            row(topRow)
            row(bottomRow)
        }
        .padding(14)
        .background(
            Color.white.opacity(0.78),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.terracotta.opacity(0.10), lineWidth: 1.5)
        )
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder
    private func row(_ ids: [ZoneID]) -> some View {
        let visible = ids.filter { zoneIDs.contains($0) }
        HStack(spacing: 10) {
            ForEach(visible, id: \.self) { id in
                let isActive = activeZoneID == id
                ZoneTile(
                    id: id,
                    gateNumber: gateNumber(for: id),
                    active: isActive,
                    completed: completedZoneIDs.contains(id),
                    activeProgress: isActive ? activeZoneProgress : 0
                )
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func gateNumber(for id: ZoneID) -> Int {
        (zoneIDs.firstIndex(of: id) ?? 0) + 1
    }
}

private struct ZoneTile: View {
    let id: ZoneID
    let gateNumber: Int
    let active: Bool
    let completed: Bool
    let activeProgress: Double

    @Environment(\.appReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(fillColor)
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(borderColor, lineWidth: active ? 3 : 1.5)
                    )
                    .shadow(
                        color: active ? Color.terracotta.opacity(0.35) : Color.clear,
                        radius: 8,
                        x: 0,
                        y: 4
                    )
                    .overlay(alignment: .topLeading) {
                        gateBadge
                            .padding(4)
                    }
                    .overlay(alignment: .topTrailing) {
                        if completed {
                            Image(systemName: "checkmark.circle.fill")
                                .font(Typography.fixed(size: 22, weight: .bold))
                                .foregroundStyle(Color.white, Color.laurel)
                                .padding(2)
                        } else {
                            BarbarianGerm(
                                size: 24,
                                strength: active ? max(0.1, 1 - activeProgress) : 1
                            )
                            .padding(2)
                        }
                    }

                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { _ in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(toothColor)
                            .frame(width: 11, height: 22)
                    }
                }
            }
            .frame(height: 58)
            .scaleEffect(active ? 1.04 : 1.0)
            .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.7), value: active)

            Text(id.mapLabel)
                .scaledFont(12, weight: .bold, design: .rounded, maxScale: 1.35)
                .multilineTextAlignment(.center)
                .foregroundStyle(active ? Color.terracottaDeep : Color.textSecondary)
                .lineLimit(2)
                .minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("zone-\(id.rawValue)")
    }

    private var gateBadge: some View {
        Text("\(gateNumber)")
            .scaledFont(11, weight: .heavy, design: .rounded, maxScale: 1.35)
            .foregroundStyle(completed ? Color.white : Color.bronzeDeep)
            .frame(width: 18, height: 18)
            .background(
                Circle().fill(completed ? Color.laurel : Color.gold.opacity(0.92))
            )
            .overlay(
                Circle().strokeBorder(Color.bronzeDeep.opacity(0.35), lineWidth: 1)
            )
    }

    private var fillColor: Color {
        if active { return Color.terracotta }
        if completed { return Color.laurel.opacity(0.16) }
        return Color.white
    }

    private var toothColor: Color {
        if active { return Color.white }
        if completed { return Color.laurel }
        return Color.terracotta.opacity(0.22)
    }

    private var borderColor: Color {
        if active { return Color.terracottaDeep }
        if completed { return Color.laurel.opacity(0.6) }
        return Color.terracotta.opacity(0.16)
    }

    private var accessibilityText: String {
        let status: String
        if active {
            status = String(localized: "now")
        } else if completed {
            status = String(localized: "liberated")
        } else {
            status = String(localized: "barbarians waiting")
        }
        return String(format: String(localized: "%@, gate %d: %@"), id.displayName, gateNumber, status)
    }
}
