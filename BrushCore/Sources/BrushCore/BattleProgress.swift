import Foundation

/// The state of one gate (one mouth zone) in the "Battle for Rome" story.
public enum GateState: String, Equatable, Sendable, CaseIterable {
    /// Not reached yet – the barbarians are still waiting at this gate.
    case waiting
    /// The gate currently being defended (brushed).
    case active
    /// Brushed – the barbarians were driven out.
    case conquered
}

/// Story-layer projection of a brushing session: every mouth zone is one
/// Roman gate, defended against the barbarian bacteria by brushing.
///
/// This is pure derived data. It never changes timers, rewards or
/// persistence; it only turns a `SessionSnapshot` into gate bookkeeping for
/// the UI and the voice announcements.
public struct BattleProgress: Equatable, Sendable {
    /// Number of gates (= zones) in the current schedule, at least 1.
    public let gateCount: Int
    /// Zero-based index of the gate currently being defended.
    public let activeGateIndex: Int
    /// True once the session reached its total duration.
    public let isFinished: Bool
    /// How far through the active gate the child is (0...1); 1 once the session is
    /// finished. Drives the gradual mosaic reveal (#39).
    public let activeGateProgress: Double

    public init(snapshot: SessionSnapshot) {
        let count = max(1, snapshot.zoneCount)
        self.gateCount = count
        self.activeGateIndex = min(max(0, snapshot.zoneIndex), count - 1)
        self.isFinished = snapshot.state == .finished
        let raw = snapshot.zoneProgress
        self.activeGateProgress =
            snapshot.state == .finished ? 1 : (raw.isFinite ? min(1, max(0, raw)) : 0)
    }

    /// One-based number of the gate currently being defended (1...gateCount).
    public var activeGateNumber: Int { activeGateIndex + 1 }

    /// How many gates have already been liberated.
    public var conqueredCount: Int { isFinished ? gateCount : activeGateIndex }

    /// How many gates still have to be liberated.
    public var remainingCount: Int { gateCount - conqueredCount }

    /// True while the child is defending the last gate.
    public var isLastGate: Bool { activeGateIndex == gateCount - 1 }

    /// True once every gate has been liberated.
    public var isVictory: Bool { isFinished }

    /// State of the gate at `index`.
    ///
    /// Out-of-range indices are answered with `.waiting` so callers (e.g.
    /// accessibility helpers) never have to guard against a crash.
    public func state(ofGateAt index: Int) -> GateState {
        guard index >= 0, index < gateCount else { return .waiting }
        if isFinished || index < activeGateIndex {
            return .conquered
        }
        if index == activeGateIndex {
            return .active
        }
        return .waiting
    }
}
