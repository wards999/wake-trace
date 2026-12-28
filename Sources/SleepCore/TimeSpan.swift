import Foundation

/// Writes when something began and ended, naming both days if it ran past midnight.
public struct TimeSpan: Sendable {
    let start: Date
    /// Nil if it wasn't recorded.
    let end: Date?
    var calendar = Calendar.current
    var locale = Locale.current

    public init(_ start: Date, _ end: Date?) { (self.start, self.end) = (start, end) }

    init(_ start: Date, _ end: Date?, timeZone: TimeZone, locale: Locale) {
        self.init(start, end)
        calendar.timeZone = timeZone
        self.locale = locale
    }

    public var crossesMidnight: Bool { end.map { !calendar.isDate(start, inSameDayAs: $0) } ?? false }

    /// "Sat, 26 Dec 2026" or "Sat 26 Dec – Mon 28 Dec". The year is left out of the longer one unless asked for.
    public func days(withYear: Bool = false) -> String {
        guard let end, end > start, crossesMidnight else {
            return start.formatted(style.weekday(.abbreviated).day().month().year())
        }
        let interval = Date.IntervalFormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
            .weekday(.abbreviated).day().month(.abbreviated)
        return (start..<end).formatted(withYear ? interval.year() : interval)
    }

    /// "10:41 to 12:29" or "Sat 10:41 to Mon 12:29".
    public var times: String {
        times { $0.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone)) }
    }

    /// The same, with each time written by `write`, so it matches the times around it.
    func times(_ write: (Date) -> String) -> String {
        func time(_ date: Date) -> String {
            crossesMidnight ? "\(date.formatted(style.weekday(.abbreviated))) \(write(date))" : write(date)
        }
        return "\(time(start)) to \(end.map(time) ?? "not recorded")"
    }

    private var style: Date.FormatStyle { Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone) }
}
