import BrushCore
import Foundation
import SwiftUI

/// Central place for user-visible copy and display data for the core enums.
///
/// English is the source language and every key is looked up through the
/// String Catalog (`Localizable.xcstrings`), which ships German and
/// Simplified Chinese translations. Keep keys stable and add translations in
/// all three languages when adding copy (validated by
/// `scripts/check_localization.py`).
enum Strings {
    // MARK: - App & navigation

    static var appName: String { String(localized: "Tooth Brush Hero") }
    static var startButton: String { String(localized: "Start brushing") }
    static var continueButton: String { String(localized: "Continue") }

    // MARK: - Celebration & story

    static var celebrationTitle: String { String(localized: "Great job!") }
    static var celebrationSubtitle: String { String(localized: "Triumph! Rome is saved!") }
    static var battleTitle: String { String(localized: "Battle for Rome") }
    static var defendFirstGate: String { String(localized: "Defend gate 1!") }
    static var homeBattleGreeting: String {
        String(localized: "Ave! The barbarians are at the gates of Rome!")
    }

    static func battleSubtitle(for schedule: BrushSchedule) -> String {
        String(format: String(localized: "Brushing time · %d gates"), schedule.count)
    }

    static func gateProgress(_ active: Int, total: Int) -> String {
        String(format: String(localized: "Gate %d of %d"), active, total)
    }

    static func gateConquered(_ gate: Int) -> String {
        String(format: String(localized: "Gate %d liberated!"), gate)
    }

    static func modeSubtitle(for schedule: BrushSchedule) -> String {
        let seconds = Int(min(ceil(schedule.totalDuration), Double(Int32.max)))
        let minutes = seconds / 60
        let remainder = seconds % 60
        let duration: String
        if minutes == 0 {
            duration =
                seconds == 1
                ? String(localized: "1 second")
                : String(format: String(localized: "%d seconds"), seconds)
        } else if remainder == 0 {
            duration =
                minutes == 1
                ? String(localized: "1 minute")
                : String(format: String(localized: "%d minutes"), minutes)
        } else {
            let minuteText =
                minutes == 1
                ? String(localized: "1 minute")
                : String(format: String(localized: "%d minutes"), minutes)
            let secondText =
                remainder == 1
                ? String(localized: "1 second")
                : String(format: String(localized: "%d seconds"), remainder)
            duration = String(format: String(localized: "%@ %@"), minuteText, secondText)
        }
        return schedule.count == 1
            ? String(format: String(localized: "%@ · 1 area"), duration)
            : String(format: String(localized: "%@ · %d areas"), duration, schedule.count)
    }

    static func todayStatus(_ count: Int) -> String {
        count == 0
            ? String(localized: "Not brushed yet today")
            : String(format: String(localized: "Already brushed %d× today"), count)
    }

    static func streakDays(_ count: Int) -> String {
        count == 1
            ? String(localized: "1 day in a row")
            : String(format: String(localized: "%d days in a row"), count)
    }

    static func coinLabel(_ count: Int) -> String {
        count == 1
            ? String(localized: "1 coin")
            : String(format: String(localized: "%d coins"), count)
    }

    // MARK: - v1.9 reward rules (#2, #3, #6)

    static var rewardCappedTitle: String {
        String(localized: "You are already a hero for today!")
    }

    static var rewardCappedDetail: String {
        String(localized: "Two rounds a day are enough. You will get more coins tomorrow.")
    }

    static var streakFreezeMessage: String {
        String(localized: "Truce! Your streak stays alive.")
    }

    static func streakResetMessage(bestStreak: Int) -> String {
        String(format: String(localized: "New campaign! Your record: %@"), streakDays(bestStreak))
    }

    // MARK: - VoiceOver announcements for the session orchestrator

    static func voiceOverStart(zone: String, gateCount: Int) -> String {
        String(format: String(localized: "Here we go: %@, gate 1 of %d."), zone, gateCount)
    }

    static func voiceOverZone(zone: String, gate: Int, total: Int) -> String {
        String(format: String(localized: "Now: %@. Gate %d of %d."), zone, gate, total)
    }

    static func voiceOverWithSurface(_ announcement: String, zone: String, surface: BrushSurface) -> String {
        String(format: String(localized: "%@ %@"), brushingCue(zone: zone, surface: surface.displayName), announcement)
    }

    static func brushingCue(zone: String, surface: String) -> String {
        String(format: String(localized: "%@ · %@"), zone, surface)
    }

    static var voiceOverPause: String {
        String(localized: "Pause. Your toothbrush is waiting for you.")
    }

    static func voiceOverResume(zone: String) -> String {
        String(format: String(localized: "Continuing with %@."), zone)
    }

    static var voiceOverFinish: String {
        "\(celebrationTitle) \(celebrationSubtitle)"
    }

    // MARK: - Parent guidance (#6)

    /// Note for parents on the celebration screen (opt-in).
    static var rebrushReminder: String {
        String(
            localized:
                "Grown-ups: check how brushing went and help clean any missed areas."
        )
    }

    // MARK: - Persistence warnings

    static var loadWarning: String {
        String(
            localized: "The saved progress could not be read. A backup was created; the app starts with fresh progress."
        )
    }

    static var saveWarning: String {
        String(localized: "Progress could not be saved.")
    }

    // MARK: - Spoken announcements (TTS)

    static func speechStart(zone: String) -> String {
        String(format: String(localized: "Ave! The barbarians are attacking! Brush first %@!"), zone)
    }

    static func speechZone(zone: String, gateNumber: Int, conqueredGate: Int?, isLast: Bool) -> String {
        if isLast {
            if let conqueredGate {
                return String(
                    format: String(localized: "Gate %d liberated! Final round: %@!"),
                    conqueredGate,
                    zone
                )
            }
            return String(format: String(localized: "Final round: %@!"), zone)
        }
        if let conqueredGate {
            return String(
                format: String(localized: "Gate %d liberated! Now gate %d: %@!"),
                conqueredGate,
                gateNumber,
                zone
            )
        }
        return String(format: String(localized: "Now gate %d: %@!"), gateNumber, zone)
    }

    static func speechResume(zone: String) -> String {
        String(format: String(localized: "Continue with %@!"), zone)
    }

    static var speechFinish: String {
        String(localized: "Triumph! Every gate is liberated! Great job!")
    }

    static var voiceUnavailableHint: String {
        String(
            localized:
                "No voice was found for the currently selected language. Download one in iOS Settings → Accessibility → Spoken Content → Voices so Milo can speak."
        )
    }
}

// MARK: - Surface display data (#6)

extension BrushSurface {
    /// Short label of the surface, e.g. "Inside".
    var displayName: String {
        switch self {
        case .outer: String(localized: "Outside")
        case .inner: String(localized: "Inside")
        case .chewing: String(localized: "Chewing surfaces")
        }
    }

    /// One-line technique hint under the ring.
    var hint: String {
        switch self {
        case .outer: String(localized: "Small circles, gentle pressure.")
        case .inner: String(localized: "Little circles on the inside too – don't skip it!")
        case .chewing: String(localized: "Scrub gently back and forth.")
        }
    }

    var symbol: String {
        switch self {
        case .outer: "mouth.fill"
        case .inner: "arrow.turn.down.left"
        case .chewing: "square.grid.3x3.fill"
        }
    }
}

// MARK: - Zone display data

extension ZoneID {
    /// Localized standalone name, e.g. "Top left".
    var displayName: String {
        switch self {
        case .obenLinks: String(localized: "Top left")
        case .obenRechts: String(localized: "Top right")
        case .untenLinks: String(localized: "Bottom left")
        case .untenRechts: String(localized: "Bottom right")
        case .vorneOben: String(localized: "Front top")
        case .vorneUnten: String(localized: "Front bottom")
        }
    }

    /// Lower-case form used inside a sentence ("Brush first top left!").
    var spokenName: String {
        displayName.lowercased()
    }

    /// Two-line label for the compact mouth map.
    var mapLabel: String {
        switch self {
        case .obenLinks: String(localized: "Top\nleft")
        case .obenRechts: String(localized: "Top\nright")
        case .untenLinks: String(localized: "Bottom\nleft")
        case .untenRechts: String(localized: "Bottom\nright")
        case .vorneOben: String(localized: "Front\ntop")
        case .vorneUnten: String(localized: "Front\nbottom")
        }
    }
}

extension UnlockRequirement {
    var localizedDetail: String {
        switch self {
        case .streak(let count): Strings.streakDays(count)
        case .sessions(let count): String(format: String(localized: "%d× brushed"), count)
        case .twoSessionsInOneDay: String(localized: "Brushed twice in one day")
        }
    }
}

// MARK: - Badge display data

extension BadgeID {
    var title: String {
        switch self {
        case .ersteBuerste: String(localized: "Legionary")
        case .fleissigerPutzer: String(localized: "Centurion")
        case .doppelPutzer: String(localized: "Gladiator")
        case .dreiTage: String(format: String(localized: "%d-Day Hero"), requirement.target)
        case .siebenTage: String(localized: "Triumphator")
        case .vierzehnTage: String(localized: "Emperor")
        case .zehnPutzer: String(localized: "Tribune")
        case .dreissigPutzer: String(localized: "Consul")
        }
    }

    var detail: String {
        requirement.localizedDetail
    }

    var symbol: String {
        switch self {
        case .ersteBuerste: "shield.fill"
        case .fleissigerPutzer: "medal.fill"
        case .doppelPutzer: "2.circle.fill"
        case .dreiTage: "flame.fill"
        case .siebenTage: "star.fill"
        case .vierzehnTage: "crown.fill"
        case .zehnPutzer: "building.columns.fill"
        case .dreissigPutzer: "trophy.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .ersteBuerste: [Color.terracotta, Color.terracottaDeep]
        case .fleissigerPutzer: [Color.gold, Color.bronze]
        case .doppelPutzer: [Color.terracottaLight, Color.imperialPurple]
        case .dreiTage: [Color.terracotta, Color.gold]
        case .siebenTage: [Color.gold, Color.terracottaDeep]
        case .vierzehnTage: [Color.imperialPurple, Color.gold]
        case .zehnPutzer: [Color.laurel, Color.bronze]
        case .dreissigPutzer: [Color.gold, Color.imperialPurple]
        }
    }
}

// MARK: - Settings copy

extension BrushMode {
    var title: String {
        self == .twoMinutes
            ? String(localized: "2 minutes")
            : String(localized: "3 minutes")
    }

    var explanation: String {
        switch self {
        case .threeMinutes:
            String(localized: "3 minutes: 6 areas × 30 seconds – top, bottom and front.")
        case .twoMinutes:
            String(localized: "2 minutes: 4 quadrants × 30 seconds – top and bottom, left and right.")
        }
    }
}

// MARK: - Milo wardrobe display data

extension Headgear {
    var displayName: String {
        switch self {
        case .none: String(localized: "No headgear")
        case .helmet: String(localized: "Legionary helmet")
        case .laurel: String(localized: "Laurel wreath")
        case .centurionHelmet: String(localized: "Centurion helmet")
        }
    }

    /// Unlock hint shown on locked cards; `nil` for items available from the start.
    var requirementText: String? {
        requirement?.localizedDetail
    }
}

extension Backgear {
    var displayName: String {
        switch self {
        case .none: String(localized: "No cape")
        case .sagum: String(localized: "Red sagum")
        case .purpleCloak: String(localized: "Purple cloak")
        }
    }

    var requirementText: String? {
        requirement?.localizedDetail
    }
}

extension ExtraGear {
    var displayName: String {
        switch self {
        case .none: String(localized: "Nothing carried")
        case .shield: String(localized: "Legionary shield")
        case .eagleStandard: String(localized: "Eagle standard")
        }
    }

    var requirementText: String? {
        requirement?.localizedDetail
    }
}

extension MiloOutfit {
    /// Short "what Milo is wearing" line for the wardrobe preview and tests.
    var summary: String {
        "\(head.displayName) · \(back.displayName) · \(extra.displayName)"
    }
}

// MARK: - Mosaic motifs (#39)

extension MosaicMotif {
    /// Name of the picture behind a gate, read out by VoiceOver.
    var displayName: String {
        switch self {
        case .laurel: String(localized: "Laurel wreath")
        case .helmet: String(localized: "Legionary helmet")
        case .eagle: String(localized: "Golden eagle")
        case .shield: String(localized: "Roman shield")
        case .amphora: String(localized: "Amphora")
        case .colosseum: String(localized: "Colosseum")
        }
    }
}

extension Strings {
    /// VoiceOver value of the mosaic while a piece is being uncovered.
    static func mosaicActivePiece(_ name: String, percentUncovered: Int) -> String {
        String(format: String(localized: "%@: %d%% uncovered"), name, percentUncovered)
    }
}

// MARK: - Puzzle picture display data

extension PuzzleImage {
    /// Bundled asset name for the picture. `PuzzleHelmet` is a dedicated
    /// 960 px, 96 x 96-tessera picture in the arena's palette (see
    /// `scripts/generate_mosaic.py`), busy enough that tiles are easy to tell apart.
    var assetName: String {
        switch self {
        case .arena: "MosaicArena"
        case .legionaryHelmet: "PuzzleHelmet"
        }
    }

    var title: String {
        switch self {
        case .arena: String(localized: "Arena")
        case .legionaryHelmet: String(localized: "Legionary helmet")
        }
    }

    var completionMessage: String {
        switch self {
        case .arena: String(localized: "You restored the arena!")
        case .legionaryHelmet: String(localized: "The legionary is ready to march!")
        }
    }

    var completionAnnouncement: String {
        switch self {
        case .arena: String(localized: "Puzzle complete! You restored the arena.")
        case .legionaryHelmet: String(localized: "Puzzle complete! The legionary is ready to march.")
        }
    }
}
