import Foundation

/// A calendar day in the user's local time zone, independent of time of day.
///
/// Using a plain year/month/day value avoids the classic bugs around UTC
/// midnight and daylight saving time when computing streaks.
public struct DayKey: Hashable, Codable, Sendable, Comparable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The local calendar day of `date`. The calendar's time zone decides
    /// which day the instant belongs to.
    public init(date: Date, calendar: Calendar = .current) {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        self.year = components.year ?? 1970
        self.month = components.month ?? 1
        self.day = components.day ?? 1
    }

    /// Days since an epoch, computed with a proleptic Gregorian calendar.
    /// Reliable for all dates used by the app without relying on Calendar.
    public var dayNumber: Int {
        Self.julianDayNumber(year: year, month: month, day: day)
    }

    /// Whole days from `self` until `other`. Positive when `other` is later.
    public func days(until other: DayKey) -> Int {
        other.dayNumber - dayNumber
    }

    public func adding(days: Int) -> DayKey {
        Self.dayKey(fromJulianDayNumber: dayNumber + days)
    }

    /// Monday of the week containing this day (Monday-based, locale
    /// independent). Used for the weekly streak forgiveness (#6).
    public var weekStartMonday: DayKey {
        // JDN 0 is a Monday, so dayNumber % 7 == 0 means Monday.
        let offset = ((dayNumber % 7) + 7) % 7
        return adding(days: -offset)
    }

    /// ISO-like textual form "yyyy-MM-dd" (also used for debugging/tests).
    public var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        lhs.dayNumber < rhs.dayNumber
    }

    // MARK: - Julian day number conversion

    /// Fliegel–Van Flandern algorithm for the proleptic Gregorian calendar.
    private static func julianDayNumber(year: Int, month: Int, day: Int) -> Int {
        let a = (14 - month) / 12
        let y = year + 4800 - a
        let m = month + 12 * a - 3
        return day + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045
    }

    /// Inverse of `julianDayNumber`.
    private static func dayKey(fromJulianDayNumber jdn: Int) -> DayKey {
        let a = jdn + 32044
        let b = (4 * a + 3) / 146097
        let c = a - (146097 * b) / 4
        let d = (4 * c + 3) / 1461
        let e = c - (1461 * d) / 4
        let m = (5 * e + 2) / 153
        let day = e - (153 * m + 2) / 5 + 1
        let month = m + 3 - 12 * (m / 10)
        let year = 100 * b + d - 4800 + m / 10
        return DayKey(year: year, month: month, day: day)
    }
}
