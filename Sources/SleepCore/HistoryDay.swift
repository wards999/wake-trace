import Foundation

/// One day of the history list, with long runs of short background wakes folded away.
public struct HistoryDay: Identifiable, Equatable, Sendable {
    public enum Entry: Identifiable, Equatable, Sendable {
        case event(SleepEvent)
        /// Stands for more background wakes than are shown. `run` identifies them.
        case more(run: Int, count: Int, isOpen: Bool)

        public var id: String {
            switch self {
            case .event(let event): "event \(event.id)"
            case .more(let run, _, _): "more \(run)"
            }
        }
    }

    /// Midnight at the start of the day.
    public let id: Date
    public let end: Date
    /// Newest first.
    public internal(set) var entries: [Entry] = []
    /// Nothing but background wakes happened.
    public internal(set) var isOnlyBackground = false

    /// Without the return to sleep after each background wake: how long the wake lasted says the same.
    public static func listed(_ events: [SleepEvent]) -> [SleepEvent] {
        events.enumerated().filter { index, event in
            !(event.kind == .sleep && event.isAfterBackgroundWake && index > 0 && events[index - 1].kind == .darkWake)
        }.map(\.element)
    }

    /// Newest day first, from events that are newest first. `opened` holds the runs to show in full.
    public static func list(_ events: [SleepEvent], folding: Bool, opened: Set<Int> = [], calendar: Calendar = .current) -> [HistoryDay] {
        var days: [HistoryDay] = []
        var index = 0
        while index < events.count {
            let start = calendar.startOfDay(for: events[index].date)
            guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { break }
            // The first always belongs, so this can't stop moving.
            var next = index + 1
            while next < events.count, events[next].date >= start { next += 1 }
            var day = HistoryDay(id: start, end: end)
            let own = events[index..<next]
            day.isOnlyBackground = own.allSatisfy { $0.kind == .darkWake }
            day.entries = folding ? fold(own, opened: opened, keep: day.isOnlyBackground ? 0 : 3) : own.map(Entry.event)
            days.append(day)
            index = next
        }
        return days
    }

    private static func fold(_ events: ArraySlice<SleepEvent>, opened: Set<Int>, keep: Int) -> [Entry] {
        var entries: [Entry] = []
        var run: [SleepEvent] = []
        func close() {
            if let first = run.first, run.count > keep + 1 {
                let isOpen = opened.contains(first.id)
                entries += (isOpen ? run : Array(run.prefix(keep))).map(Entry.event)
                entries.append(.more(run: first.id, count: run.count - keep, isOpen: isOpen))
            } else {
                entries += run.map(Entry.event)
            }
            run = []
        }
        for event in events {
            // A long one is worth seeing.
            if event.kind == .darkWake, (event.duration ?? 0) < Night.longWake { run.append(event); continue }
            close()
            entries.append(.event(event))
        }
        close()
        return entries
    }
}
