import Foundation

/// What a day's background wakes came to, so a long list of them can be judged at a glance.
public struct DayTotal: Equatable, Sendable {
    public internal(set) var wakes = 0
    /// Nil when no wake's length was recorded.
    public internal(set) var seconds: Int?
    /// Percentage points lost while asleep on battery. Nil when that wasn't measured, such as while plugged in.
    public internal(set) var batteryLost: Int?

    /// Nil on a day without background wakes.
    public var text: String? {
        guard wakes > 0 else { return nil }
        var parts = ["\(wakes) background \(wakes == 1 ? "wake" : "wakes")"]
        if let seconds { parts.append("awake \(ReportWriter.exactDuration(seconds)) in total") }
        if let batteryLost { parts.append(batteryLost > 0 ? "\(batteryLost)% battery lost asleep" : "no battery lost asleep") }
        return parts.joined(separator: " · ")
    }

    /// Totals by midnight at the start of the day, from the whole history whatever the list is showing.
    public static func byDay(_ history: SleepHistory, calendar: Calendar = .current) -> [Date: DayTotal] {
        var totals: [Date: DayTotal] = [:]
        var previous: SleepEvent?
        var day: DateInterval?
        for event in history.events where event.kind != .failure {
            // Finding the day is slow, and most events are on the same one as the last.
            if !(day.map { event.date >= $0.start && event.date < $0.end } ?? false) { day = calendar.dateInterval(of: .day, for: event.date) }
            guard let day else { continue }
            var total = totals[day.start] ?? DayTotal()
            if event.kind == .darkWake {
                total.wakes += 1
                if let seconds = event.duration { total.seconds = (total.seconds ?? 0) + seconds }
            }
            // A drop shows up at the next event, so it counts on that day. Drops while in use don't count.
            if let previous, previous.kind != .fullWake, previous.powerSource == "Battery", event.powerSource == "Battery",
               let before = previous.charge, let after = event.charge,
               !history.restarts.contains(where: { $0 > previous.date && $0 <= event.date }) {
                // Adding rises too keeps a reading that wavers from counting as a loss.
                total.batteryLost = (total.batteryLost ?? 0) + before - after
            }
            totals[day.start] = total
            previous = event
        }
        return totals
    }
}
