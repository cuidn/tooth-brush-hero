import Foundation

/// User-adjustable settings, persisted together with the reward progress.
public struct AppSettings: Codable, Equatable, Sendable {
    /// Standard brushing mode (3 minutes for six zones / 2 minutes for quadrants).
    public var mode: BrushMode
    /// German voice guidance on/off.
    public var voiceEnabled: Bool
    /// Chimes, zone horn and finish fanfare on/off.
    public var soundEnabled: Bool
    /// Roman march during brushing on/off (v1.5, default on).
    public var musicEnabled: Bool
    /// Show parents a "re-brush together" line after a session (#6). Off by default.
    public var rebrushReminder: Bool
    /// Grid size of a newly started Arena mosaic puzzle (#45). One of
    /// `PuzzleState.allowedGridSizes`; invalid or missing values fall back to 8.
    public var puzzleGridSize: Int

    public init(
        mode: BrushMode = .threeMinutes,
        voiceEnabled: Bool = true,
        soundEnabled: Bool = true,
        musicEnabled: Bool = true,
        rebrushReminder: Bool = false,
        puzzleGridSize: Int = PuzzleState.defaultGridSize
    ) {
        self.mode = mode
        self.voiceEnabled = voiceEnabled
        self.soundEnabled = soundEnabled
        self.musicEnabled = musicEnabled
        self.rebrushReminder = rebrushReminder
        self.puzzleGridSize =
            PuzzleState.allowedGridSizes.contains(puzzleGridSize)
            ? puzzleGridSize : PuzzleState.defaultGridSize
    }

    private enum CodingKeys: String, CodingKey {
        case mode
        case voiceEnabled
        case soundEnabled
        case musicEnabled
        case rebrushReminder
        case puzzleGridSize
    }

    /// Tolerant decoding: saves from v1.0 - v1.4 have no `musicEnabled` key
    /// and fall back to `true` (the march is on by default). Every key is
    /// read with a default, and even an unknown enum value falls back instead
    /// of invalidating the whole save. `encode(to:)` is still synthesised.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.mode = (try? container.decodeIfPresent(BrushMode.self, forKey: .mode)) ?? .threeMinutes
        self.voiceEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .voiceEnabled)) ?? true
        self.soundEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .soundEnabled)) ?? true
        self.musicEnabled = (try? container.decodeIfPresent(Bool.self, forKey: .musicEnabled)) ?? true
        self.rebrushReminder = (try? container.decodeIfPresent(Bool.self, forKey: .rebrushReminder)) ?? false
        let gridSize =
            (try? container.decodeIfPresent(Int.self, forKey: .puzzleGridSize)) ?? PuzzleState.defaultGridSize
        self.puzzleGridSize = PuzzleState.allowedGridSizes.contains(gridSize) ? gridSize : PuzzleState.defaultGridSize
    }
}

/// Everything that is persisted between app launches.
public struct AppProgress: Codable, Equatable, Sendable {
    /// Schema version written by this build.
    ///
    /// Saves written before v1.6 had no version field and decode as version 1.
    /// v1.6 (version 2) introduced this field and tolerant decoding of all
    /// nested types; future migrations branch on this value.
    public static let currentSchemaVersion = 2

    public var schemaVersion: Int
    public var rewards: RewardState
    public var settings: AppSettings
    /// Free-play mosaic artwork (v1.3).
    public var workshop: WorkshopState
    /// Milo's selected wardrobe items (v1.4).
    public var outfit: MiloOutfit
    /// Parent-gate failure counter and lockout (v1.7, #21).
    public var parentGate: ParentGateGuard
    /// Session in progress, offered for continuation after a relaunch (v1.8, #8).
    public var activeSession: ActiveSessionRecord?
    /// Whether the first-run intro was shown or skipped (#6). Saves written
    /// before this field existed count as completed once the player has
    /// finished a session, so existing players never see the intro.
    public var onboardingCompleted: Bool

    public init(
        schemaVersion: Int = AppProgress.currentSchemaVersion,
        rewards: RewardState = RewardState(),
        settings: AppSettings = AppSettings(),
        workshop: WorkshopState = WorkshopState(),
        outfit: MiloOutfit = MiloOutfit(),
        parentGate: ParentGateGuard = ParentGateGuard(),
        activeSession: ActiveSessionRecord? = nil,
        onboardingCompleted: Bool = false
    ) {
        self.schemaVersion = schemaVersion
        self.rewards = rewards
        self.settings = settings
        self.workshop = workshop
        self.outfit = outfit
        self.parentGate = parentGate
        self.activeSession = activeSession
        self.onboardingCompleted = onboardingCompleted
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case rewards
        case settings
        case workshop
        case outfit
        case parentGate
        case activeSession
        case onboardingCompleted
    }

    /// Custom decoding keeps saves from earlier versions readable:
    /// - `schemaVersion` is new in v1.6 and defaults to 1 when missing.
    /// - `workshop` (v1.3) and `outfit` (v1.4) default to empty/default.
    /// - `rewards` / `settings` are tolerant structs themselves; if their
    ///   top-level JSON type is wrong the decoder still throws, so the store
    ///   can back up the payload instead of silently discarding it.
    /// `encode(to:)` is still synthesised.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.schemaVersion = (try? container.decodeIfPresent(Int.self, forKey: .schemaVersion)) ?? 1
        self.rewards = try container.decodeIfPresent(RewardState.self, forKey: .rewards) ?? RewardState()
        self.settings = try container.decodeIfPresent(AppSettings.self, forKey: .settings) ?? AppSettings()
        self.workshop = try container.decodeIfPresent(WorkshopState.self, forKey: .workshop) ?? WorkshopState()
        self.outfit = try container.decodeIfPresent(MiloOutfit.self, forKey: .outfit) ?? MiloOutfit()
        self.parentGate =
            (try? container.decodeIfPresent(ParentGateGuard.self, forKey: .parentGate))
            ?? ParentGateGuard()
        // A malformed active-session record must never invalidate the whole
        // save: ignore it and start fresh (#8).
        self.activeSession =
            (try? container.decodeIfPresent(ActiveSessionRecord.self, forKey: .activeSession))
            ?? nil
        self.onboardingCompleted =
            (try? container.decodeIfPresent(Bool.self, forKey: .onboardingCompleted))
            ?? (self.rewards.completedSessions > 0)
    }
}
