import Foundation

// MARK: - Headgear

/// Headgear Milo can wear in his wardrobe ("Milos Garderobe", v1.4).
public enum Headgear: String, Codable, CaseIterable, Sendable {
    case none
    case helmet
    case laurel
    case centurionHelmet

    /// Whether the child has earned this item with the given reward state.
    public func isUnlocked(by rewards: RewardState) -> Bool {
        switch self {
        case .none, .helmet:
            true
        case .laurel:
            rewards.bestStreak >= 3
        case .centurionHelmet:
            rewards.bestStreak >= 7
        }
    }
}

// MARK: - Back gear

/// Capes / cloaks for Milo.
public enum Backgear: String, Codable, CaseIterable, Sendable {
    case none
    case sagum
    case purpleCloak

    public func isUnlocked(by rewards: RewardState) -> Bool {
        switch self {
        case .none:
            true
        case .sagum:
            rewards.completedSessions >= 5
        case .purpleCloak:
            rewards.bestStreak >= 14
        }
    }
}

// MARK: - Extra gear

/// Extra items Milo can carry or wear.
public enum ExtraGear: String, Codable, CaseIterable, Sendable {
    case none
    case shield
    case eagleStandard

    public func isUnlocked(by rewards: RewardState) -> Bool {
        switch self {
        case .none:
            true
        case .shield:
            rewards.completedSessions >= 10
        case .eagleStandard:
            rewards.completedSessions >= 30
        }
    }
}

// MARK: - Outfit

/// Milo's selected outfit: one item per slot. Persisted with the progress.
///
/// The default is the classic legionary helmet (the look Milo had since
/// v1.1), so existing saves render exactly as before until the child changes
/// something.
public struct MiloOutfit: Codable, Equatable, Sendable {
    public var head: Headgear
    public var back: Backgear
    public var extra: ExtraGear

    public init(
        head: Headgear = .helmet,
        back: Backgear = .none,
        extra: ExtraGear = .none
    ) {
        self.head = head
        self.back = back
        self.extra = extra
    }

    private enum CodingKeys: String, CodingKey {
        case head
        case back
        case extra
    }

    /// Tolerant decoding (#13): missing or unknown items fall back to the
    /// slot defaults. `encode(to:)` is synthesised.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.head = (try? container.decodeIfPresent(Headgear.self, forKey: .head)) ?? .helmet
        self.back = (try? container.decodeIfPresent(Backgear.self, forKey: .back)) ?? .none
        self.extra = (try? container.decodeIfPresent(ExtraGear.self, forKey: .extra)) ?? .none
    }

    /// Replaces items the child has not unlocked yet with safe defaults.
    ///
    /// Rewards never shrink, but a hand-edited or older save could reference
    /// something unavailable; displaying the sanitised outfit keeps Milo
    /// renderable without deleting the selection.
    public func sanitized(for rewards: RewardState) -> MiloOutfit {
        var result = self
        if !result.head.isUnlocked(by: rewards) {
            result.head = .helmet
        }
        if !result.back.isUnlocked(by: rewards) {
            result.back = .none
        }
        if !result.extra.isUnlocked(by: rewards) {
            result.extra = .none
        }
        return result
    }
}
