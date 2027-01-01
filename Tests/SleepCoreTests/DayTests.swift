import XCTest
@testable import SleepCore

final class DayTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func read(_ lines: [String]) -> (SleepHistory, [Night]) {
        let history = HistoryBuilder.build(from: lines.joined(separator: "\n"))
        return (history, NightBuilder.nights(in: history))
    }
    private func line(_ time: String, _ domain: String, _ text: String, _ source: String = "BATT", seconds: Int = 10) -> String {
        "2026-02-\(time):00 +0000 \(domain.padding(toLength: 20, withPad: " ", startingAt: 0))\t\(text) Using \(source) (Charge:80%) \(seconds) secs"
    }
    private func sleep(_ time: String, _ source: String = "BATT") -> String { line(time, "Sleep", "Entering Sleep state due to 'Clamshell Sleep'", source) }
    private func back(_ time: String) -> String { line(time, "Sleep", "Entering Sleep state due to 'Maintenance Sleep'") }
    private func wake(_ time: String, _ source: String = "BATT") -> String { line(time, "Wake", "Wake from Deep Idle [CDNVA] : due to lidopen", source) }
    private func dark(_ time: String, seconds: Int = 10) -> String { line(time, "DarkWake", "DarkWake from Deep Idle [CDN] : due to rtc/Maintenance", seconds: seconds) }
    private func at(_ day: Int, _ hour: Double) throws -> Date {
        try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 2, day: day))).addingTimeInterval(hour * 3600)
    }

    func testASleepAcrossMidnightIsSplitBetweenDays() throws {
        let (history, nights) = read([wake("10 08:00"), sleep("10 20:00"), dark("10 23:00"), back("10 23:01"), wake("12 06:00")])
        let days = DayTimeline.week(history: history, nights: nights, calendar: calendar)
        XCTAssertEqual(days.map(\.id), [try at(10, 0), try at(11, 0), try at(12, 0)])
        XCTAssertEqual(days[0].parts, [.init(isAsleep: false, start: try at(10, 8), end: try at(10, 20)),
                                       .init(isAsleep: true, start: try at(10, 20), end: try at(11, 0))])
        XCTAssertEqual(days[1].parts, [.init(isAsleep: true, start: try at(11, 0), end: try at(12, 0))])
        XCTAssertEqual(days.map(\.secondsAwake), [12 * 3600, 0, 0])
        XCTAssertEqual(days.map(\.hasGaps), [true, false, false]) // The log began at 8:00.
        XCTAssertEqual(days[2].recordedEnd, try at(12, 6))
        XCTAssertEqual(days[0].position(of: try at(10, 6)), 0.25)
        XCTAssertEqual(days[0].part(at: try at(10, 21))?.isAsleep, true)
        XCTAssertNil(days[0].part(at: try at(10, 7)))
    }

    func testTheMacIsAwakeSinceItsLastWake() throws {
        let (history, nights) = read([sleep("10 20:00"), wake("11 06:00")])
        XCTAssertEqual(DayTimeline.week(history: history, nights: nights, now: try at(11, 9), calendar: calendar).last?.secondsAwake, 3 * 3600)
        // A log that stops while asleep doesn't say what came next.
        let (open, openNights) = read([sleep("10 20:00")])
        let last = try XCTUnwrap(DayTimeline.week(history: open, nights: openNights, now: try at(11, 9), calendar: calendar).last)
        XCTAssertEqual(last.parts, [])
        XCTAssertTrue(last.hasGaps)
    }

    func testOnlyAWeekIsShown() throws {
        let (history, nights) = read((1...20).flatMap { [wake(String(format: "%02d 08:00", $0)), sleep(String(format: "%02d 20:00", $0))] })
        let days = DayTimeline.week(history: history, nights: nights, calendar: calendar)
        XCTAssertEqual(days.map { calendar.component(.day, from: $0.id) }, Array(14...20))
        XCTAssertTrue(days.allSatisfy { !$0.hasGaps && $0.secondsAwake == 12 * 3600 })
        XCTAssertEqual(days[0].parts.first?.start, try at(14, 0)) // Asleep since the 13th.
        XCTAssertEqual(DayTimeline.week(history: SleepHistory(), nights: []), [])
    }

    func testTimeBeforeARestartIsNotGuessed() throws {
        let (history, nights) = read([wake("10 00:00"), "2026-02-10 09:00:00 +0000 Start               \tpowerd process is started", sleep("10 12:00")])
        let day = try XCTUnwrap(DayTimeline.week(history: history, nights: nights, calendar: calendar).first)
        XCTAssertEqual(day.parts, [.init(isAsleep: false, start: try at(10, 9), end: try at(10, 12))])
        XCTAssertTrue(day.hasGaps)
    }

    func testChargingIsMarked() throws {
        let (history, nights) = read([wake("10 08:00"), sleep("10 10:00", "AC"), wake("10 12:00", "AC"), sleep("10 20:00"), wake("10 22:00")])
        let day = try XCTUnwrap(DayTimeline.week(history: history, nights: nights, calendar: calendar).first)
        XCTAssertEqual(day.charging.map(\.start).min(), try at(10, 8))
        XCTAssertEqual(day.charging.map(\.end).max(), try at(10, 20))
    }

    func testHistoryHasOneRowForEachBackgroundWake() {
        let (history, _) = read([sleep("10 20:00"), dark("10 21:00"), back("10 21:01"), dark("10 22:00"), back("10 22:01"), wake("10 23:00")])
        XCTAssertEqual(HistoryDay.listed(history.events).map(\.kind), [.sleep, .darkWake, .darkWake, .fullWake])
        // The example's sleep to cool down is not a normal return to sleep, so it stays.
        let example = HistoryDay.listed(HistoryBuilder.build(from: ExampleLog.text).events)
        XCTAssertTrue(example.contains { $0.rawCause == "Dark Wake Thermal Emergency" })
        XCTAssertFalse(example.contains { $0.rawCause == "Maintenance Sleep" })
    }

    func testLongRunsOfWakesAreFolded() throws {
        let hours = (0..<8).flatMap { [dark("11 0\($0):00"), back("11 0\($0):01")] }
        let (history, _) = read([sleep("10 23:00"), dark("10 23:30")] + hours + [wake("11 09:00"), sleep("11 10:00"), dark("12 05:00", seconds: 1200)])
        let events = Array(HistoryDay.listed(history.events).reversed())
        let days = HistoryDay.list(events, folding: true, calendar: calendar)
        XCTAssertEqual(days.map(\.id), [try at(12, 0), try at(11, 0), try at(10, 0)])
        XCTAssertEqual(days.map(\.entries.count), [1, 6, 2]) // The 20 minute wake is always shown.
        XCTAssertEqual(days.map(\.isOnlyBackground), [true, false, false])
        guard case .more(let run, 5, false) = days[1].entries.last else { return XCTFail("\(days[1].entries)") }
        let open = HistoryDay.list(events, folding: true, opened: [run], calendar: calendar)
        XCTAssertEqual(open[1].entries.count, 11) // Two events, eight wakes and Show Fewer.
        XCTAssertEqual(HistoryDay.list(events, folding: false, calendar: calendar).map(\.entries.count), [1, 10, 2])
    }

    func testADaysBackgroundWakesAreAddedUp() throws {
        func charge(_ line: String, _ percent: Int) -> String { line.replacingOccurrences(of: "Charge:80%", with: "Charge:\(percent)%") }
        let (history, _) = read([
            charge(wake("10 08:00"), 90), charge(sleep("10 20:00"), 70), // In use, so these 20 don't count.
            charge(dark("10 22:00", seconds: 6), 70), charge(back("10 22:01"), 70),
            charge(dark("11 01:00", seconds: 50), 69), charge(back("11 01:01"), 70), charge(dark("11 02:00", seconds: 16), 68),
            charge(back("11 02:01"), 68), charge(wake("11 08:00"), 67),
            charge(sleep("12 20:00", "AC"), 80), charge(wake("12 23:00", "AC"), 79),
        ])
        let totals = DayTotal.byDay(history, calendar: calendar)
        XCTAssertEqual(totals[try at(10, 0)]?.text, "1 background wake · awake 6s in total · no battery lost asleep")
        XCTAssertEqual(totals[try at(11, 0)]?.text, "2 background wakes · awake 1m 6s in total · 3% battery lost asleep")
        XCTAssertEqual(totals[try at(12, 0)], DayTotal()) // Plugged in, and nothing woke it.
        XCTAssertNil(DayTotal().text)
    }

    func testChargeLostAcrossARestartIsNotCounted() throws {
        let (history, _) = read([sleep("10 08:00"), "2026-02-10 09:00:00 +0000 Start               \tpowerd process is started",
                                 dark("10 10:00").replacingOccurrences(of: "Charge:80%", with: "Charge:50%")])
        XCTAssertEqual(DayTotal.byDay(history, calendar: calendar)[try at(10, 0)]?.text, "1 background wake · awake 10s in total")
    }

    func testADayAsleepIsOneLine() {
        let (history, _) = read((10...19).map { dark("10 \($0):00") })
        let days = HistoryDay.list(history.events.reversed(), folding: true, calendar: calendar)
        XCTAssertEqual(days.map(\.entries.count), [1])
        XCTAssertEqual(days.map(\.isOnlyBackground), [true])
    }
}
