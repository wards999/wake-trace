import XCTest
@testable import SleepCore

final class TimeSpanTests: XCTestCase {
    private func span(_ from: String, _ to: String?, zone: String = "UTC") throws -> TimeSpan {
        let read = { (text: String) in try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-12-\(text):00Z")) }
        return TimeSpan(try read(from), try to.map(read), timeZone: try XCTUnwrap(TimeZone(identifier: zone)), locale: Locale(identifier: "en_GB"))
    }
    /// Date ranges are written with thin spaces around the dash.
    private func plain(_ text: String) -> String {
        text.replacingOccurrences(of: "[\\u2009\\u202F\\u00A0]", with: " ", options: .regularExpression)
    }

    func testOneDay() throws {
        let nap = try span("25T15:45", "25T17:59")
        XCTAssertEqual(plain(nap.days()), "Fri, 25 Dec 2026")
        XCTAssertEqual(nap.times, "15:45 to 17:59")
    }

    func testTwoDaysAsleepNamesBothEnds() throws {
        let long = try span("26T10:41", "28T12:29")
        XCTAssertEqual(plain(long.days()), "Sat 26 Dec – Mon 28 Dec")
        XCTAssertTrue(plain(long.days(withYear: true)).hasSuffix("Mon, 28 Dec 2026"), long.days(withYear: true))
        XCTAssertEqual(long.times, "Sat 10:41 to Mon 12:29")
    }

    func testTheMacsOwnMidnightCounts() throws {
        XCTAssertFalse(try span("26T22:30", "26T23:30").crossesMidnight)
        XCTAssertTrue(try span("26T22:30", "26T23:30", zone: "Europe/Paris").crossesMidnight)
    }

    func testNoEndRecorded() throws {
        let open = try span("26T10:41", nil)
        XCTAssertEqual(plain(open.days()), "Sat, 26 Dec 2026")
        XCTAssertEqual(open.times, "10:41 to not recorded")
    }
}
