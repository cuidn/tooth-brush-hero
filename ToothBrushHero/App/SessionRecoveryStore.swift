import BrushCore
import Foundation
import Observation

/// Persisted "session in progress" record and its 2-hour restore window (#8).
@MainActor
@Observable
final class SessionRecoveryStore {
    @ObservationIgnored private let repository: ProgressRepository
    @ObservationIgnored private let clock: AppClock

    init(repository: ProgressRepository, clock: AppClock) {
        self.repository = repository
        self.clock = clock
    }

    var activeSession: ActiveSessionRecord? { repository.activeSession }

    /// The persisted session that may be offered as "Weiterputzen?" now, or
    /// `nil` when there is none or it has expired (2 h window).
    var restorableSession: ActiveSessionRecord? {
        guard let record = repository.activeSession, record.isRestorable(at: clock.now) else {
            return nil
        }
        return record
    }

    /// Saves a lightweight session-in-progress record (paused or running).
    func setActiveSession(_ record: ActiveSessionRecord) {
        repository.activeSession = record
        repository.persist()
    }

    /// Clears the saved session (quit, fresh start or consumed on completion).
    func clearActiveSession() {
        guard repository.activeSession != nil else { return }
        repository.activeSession = nil
        repository.persist()
    }

    /// Clears the record without writing; used for cross-store operations that
    /// persist once afterwards (RewardsStore.completeSession and mode changes).
    func clearWithoutPersisting() {
        repository.activeSession = nil
    }
}
