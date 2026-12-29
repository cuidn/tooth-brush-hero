import Foundation

/// Injectable time source (#14, #17).
///
/// `uptime` is monotonic (seconds since boot, unaffected by wall-clock
/// changes, DST or the user changing the time manually) and is the only time
/// base for session timing. `now` is the wall clock used for calendar days,
/// parent-gate lockouts and the displayed date.
protocol AppClock: AnyObject {
    var now: Date { get }
    var uptime: TimeInterval { get }
}

final class SystemClock: AppClock {
    var now: Date { Date() }
    var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
}
