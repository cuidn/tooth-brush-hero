import Combine
import Foundation
import Observation
import UIKit

/// Observable calendar/day source (#8, #14). Views that derive state from the
/// current day read `dayRevision`/`calendar` through their store so they still
/// refresh at midnight or after a time-zone change once AppModel is split into
/// per-domain observable stores.
@MainActor
@Observable
final class AppDateContext {
    private(set) var calendar: Calendar
    /// Incremented whenever the calendar day, time zone or system clock may
    /// have changed, so SwiftUI re-evaluates date-derived state at midnight
    /// even without a user interaction (#14).
    private(set) var dayRevision: Int = 0

    let clock: AppClock
    @ObservationIgnored private let calendarIsPinned: Bool
    @ObservationIgnored private var timeCancellables: Set<AnyCancellable> = []

    init(clock: AppClock, calendar: Calendar? = nil) {
        self.clock = clock
        self.calendar = calendar ?? .current
        self.calendarIsPinned = calendar != nil
        observeTimeChanges()
    }

    private func observeTimeChanges() {
        let center = NotificationCenter.default
        let names: [Notification.Name] = [
            .NSCalendarDayChanged,
            .NSSystemTimeZoneDidChange,
            UIApplication.significantTimeChangeNotification,
        ]
        for name in names {
            center.publisher(for: name)
                .sink { [weak self] _ in
                    Task { @MainActor in
                        self?.refresh()
                    }
                }
                .store(in: &timeCancellables)
        }
    }

    /// Re-reads the system calendar and invalidates derived day state.
    /// Called by the notifications above and directly in unit tests.
    func refresh() {
        if !calendarIsPinned {
            calendar = Calendar.current
        }
        dayRevision &+= 1
    }
}
