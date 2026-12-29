import Foundation

public enum UnlockRequirement: Equatable, Sendable {
    case streak(Int)
    case sessions(Int)
    case twoSessionsInOneDay

    public var target: Int {
        switch self {
        case .streak(let target), .sessions(let target): target
        case .twoSessionsInOneDay: 2
        }
    }

    public func progress(for state: RewardState) -> (current: Int, target: Int) {
        switch self {
        case .streak(let target): (state.bestStreak, target)
        case .sessions(let target): (state.completedSessions, target)
        case .twoSessionsInOneDay: (state.sessionsByDay.values.max() ?? 0, 2)
        }
    }

    public func isMet(by state: RewardState) -> Bool {
        let progress = progress(for: state)
        return progress.current >= progress.target
    }
}

// MARK: - Headgear

/// Headgear Milo can wear in his wardrobe ("Milos Garderobe", v1.4).
public enum Headgear: String, Codable, CaseIterable, Sendable {
    case none
    case helmet
    case laurel
    case centurionHelmet

    /// Whether the child has earned this item with the given reward state.
    public var requirement: UnlockRequirement? {
        switch self {
        case .none, .helmet: nil
        case .laurel: .streak(3)
        case .centurionHelmet: .streak(7)
        }
    }

    public func isUnlocked(by rewards: RewardState) -> Bool {
        requirement?.isMet(by: rewards) ?? true
    }
}

// MARK: - Back gear

/// Capes / cloaks for Milo.
public enum Backgear: String, Codable, CaseIterable, Sendable {
    case none
    case sagum
    case purpleCloak

    public var requirement: UnlockRequirement? {
        switch self {
        case .none: nil
        case .sagum: .sessions(5)
        case .purpleCloak: .streak(14)
        }
    }

    public func isUnlocked(by rewards: RewardState) -> Bool {
        requirement?.isMet(by: rewards) ?? true
    }
}

// MARK: - Extra gear

/// Extra items Milo can carry or wear.
public enum ExtraGear: String, Codable, CaseIterable, Sendable {
    case none
    case shield
    case eagleStandard

    public var requirement: UnlockRequirement? {
        switch self {
        case .none: nil
        case .shield: .sessions(10)
        case .eagleStandard: .sessions(30)
        }
    }

    public func isUnlocked(by rewards: RewardState) -> Bool {
        requirement?.isMet(by: rewards) ?? true
    }
}

/// The same wardrobe entries used by the selection screen and Home counter.
public enum GearCatalog {
    public static var requirements: [UnlockRequirement?] {
        Headgear.allCases.map(\.requirement)
            + Backgear.allCases.map(\.requirement)
            + ExtraGear.allCases.map(\.requirement)
    }

    public static func unlockedCount(by rewards: RewardState) -> Int {
        requirements.filter { $0?.isMet(by: rewards) ?? true }.count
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
