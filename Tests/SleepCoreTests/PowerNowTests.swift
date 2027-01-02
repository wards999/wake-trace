import XCTest
@testable import SleepCore

final class PowerNowTests: XCTestCase {
    /// As macOS describes a MacBook's battery.
    private func battery(_ changes: [String: Any]) -> PowerNow? {
        PowerNow(["Type": "InternalBattery", "Name": "InternalBattery-0", "Is Present": true, "Current Capacity": 32, "Max Capacity": 100,
                  "Is Charging": false, "Power Source State": "Battery Power", "Time to Empty": 250, "Time to Full Charge": 0]
            .merging(changes) { $1 })
    }

    func testOnBattery() {
        XCTAssertEqual(battery([:])?.title, "On battery")
        XCTAssertEqual(battery([:])?.detail, "32%, about 4h 10m left")
        XCTAssertEqual(battery(["Time to Empty": -1])?.detail, "32%") // Just unplugged.
    }

    func testOnCharge() {
        let plugged: [String: Any] = ["Power Source State": "AC Power", "Is Charging": true, "Time to Empty": 0, "Time to Full Charge": 80]
        XCTAssertEqual(battery(plugged)?.title, "On charge")
        XCTAssertEqual(battery(plugged)?.detail, "32%, full in about 1h 20m")
        XCTAssertEqual(battery(plugged.merging(["Time to Full Charge": -1]) { $1 })?.detail, "32%, charging")
        XCTAssertEqual(battery(plugged.merging(["Time to Full Charge": 60]) { $1 })?.detail, "32%, full in about 1h")
    }

    func testPluggedInButNotCharging() {
        let held = battery(["Power Source State": "AC Power", "Current Capacity": 80])
        XCTAssertEqual(held?.title, "Plugged in")
        XCTAssertEqual(held?.detail, "80%, not charging")
        XCTAssertEqual(battery(["Power Source State": "AC Power", "Current Capacity": 100, "Is Charged": true])?.detail, "100%, fully charged")
    }

    func testOnlyTheMacsOwnBattery() {
        XCTAssertNil(battery(["Type": "UPS"]))
        XCTAssertNil(battery(["Is Present": false]))
        XCTAssertNil(PowerNow([:]))
    }
}
