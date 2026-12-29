import Foundation

/// One calendar day, midnight to midnight, split into when the Mac was asleep and awake.
public struct DayTimeline: Identifiable, Equatable, Sendable {
    public struct Part: Equatable, Sendable {
        public let isAsleep: Bool
        public let start: Date
        public let end: Date
    }

    /// Midnight at the start of the day.
    public let id: Date
    /// The next midnight.
    public let end: Date
    /// Where the record stops, which is part way through the last day.
    public let recordedEnd: Date
    /// Oldest first. Time that wasn't recorded is left out, so there can be gaps.
    public internal(set) var parts: [Part] = []
    /// Plugged in or charged, awake or asleep.
    public internal(set) var charging: [DateInterval] = []

    public var secondsAwake: Int {
        Int(parts.filter { !$0.isAsleep }.map { $0.end.timeIntervalSince($0.start) }.reduce(0, +).rounded())
    }
    public var hasGaps: Bool {
        recordedEnd.timeIntervalSince(id) - parts.map { $0.end.timeIntervalSince($0.start) }.reduce(0, +) > 60
    }
    public func part(at date: Date) -> Part? { parts.first { $0.start <= date && date < $0.end } }

    /// How far through the day a moment is, from 0 to 1. Right on days when the clocks change too.
    public func position(of date: Date) -> Double {
        min(1, max(0, date.timeIntervalSince(id) / end.timeIntervalSince(id)))
    }

    /// The last week, oldest first. `now` is for a log that is still being written, where the Mac is awake after its last wake.
    public static func week(history: SleepHistory, nights: [Night], now: Date? = nil, calendar: Calendar = .current) -> [DayTimeline] {
        let events = history.events.filter { $0.kind != .failure }
        guard let last = events.last else { return [] }
        let until = max(now ?? last.date, last.date)
        let today = calendar.startOfDay(for: until)
        guard let first = calendar.date(byAdding: .day, value: -6, to: today) else { return [] }
        // The one before the week began says how it began.
        let recent = Array(events[(events.lastIndex { $0.date <= first } ?? 0)...])

        var parts: [Part] = []
        func add(_ isAsleep: Bool, _ start: Date, _ end: Date) {
            guard end > start else { return }
            if let last = parts.last, last.isAsleep == isAsleep, last.end == start {
                parts[parts.count - 1] = Part(isAsleep: isAsleep, start: last.start, end: end)
            } else {
                parts.append(Part(isAsleep: isAsleep, start: start, end: end))
            }
        }
        for (index, event) in recent.enumerated() {
            let isLast = index == recent.count - 1
            let next = isLast ? until : recent[index + 1].date
            // When it restarted, what happened before that isn't known.
            if let restart = history.restarts.filter({ event.date < $0 && $0 <= next }).max() {
                add(false, restart, next)
            } else if event.kind == .fullWake {
                add(false, event.date, next)
            } else if !isLast {
                add(true, event.date, next)
            }
        }

        var recentHistory = history
        recentHistory.events = recent
        let charging = BatteryStretch.find(in: recentHistory, nights: nights.filter { ($0.events.last?.date ?? $0.start) >= recent[0].date })
            .filter { $0.kind == .charging }

        return (0..<7).compactMap { offset in
            guard let start = calendar.date(byAdding: .day, value: offset, to: first),
                  let end = calendar.date(byAdding: .day, value: 1, to: start),
                  // Days before the log began would be empty rows.
                  end > events[0].date else { return nil }
            var day = DayTimeline(id: start, end: end, recordedEnd: min(end, until))
            day.parts = parts.filter { $0.end > start && $0.start < end }
                .map { Part(isAsleep: $0.isAsleep, start: max(start, $0.start), end: min(end, $0.end)) }
            day.charging = charging.filter { $0.end > start && $0.start < end }
                .map { DateInterval(start: max(start, $0.start), end: min(end, $0.end)) }
            return day
        }
    }
}
