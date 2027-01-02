import Foundation

/// What the Mac is running on at this moment.
public struct PowerNow: Equatable, Sendable {
    public enum State: Sendable { case onBattery, charging, full, notCharging }

    public let state: State
    public let percent: Int
    /// Until empty or full. Nil while macOS is still working it out.
    public let minutes: Int?

    /// Reads one of macOS's power source descriptions. Nil if it isn't the Mac's own battery.
    public init?(_ source: [String: Any]) {
        guard source["Type"] as? String == "InternalBattery", source["Is Present"] as? Bool != false,
              let charge = source["Current Capacity"] as? Int, let most = source["Max Capacity"] as? Int, most > 0 else { return nil }
        percent = min(100, Int((Double(charge) / Double(most) * 100).rounded()))
        let isCharging = source["Is Charging"] as? Bool == true
        state = source["Power Source State"] as? String != "AC Power" ? .onBattery
            : isCharging ? .charging : source["Is Charged"] as? Bool == true || percent == 100 ? .full : .notCharging
        let left = switch state {
        case .onBattery: source["Time to Empty"] as? Int
        case .charging: source["Time to Full Charge"] as? Int
        case .full, .notCharging: Int?.none
        }
        minutes = left.flatMap { $0 > 0 ? $0 : nil }
    }

    public var title: String {
        switch state {
        case .onBattery: "On battery"
        case .charging: "On charge"
        case .full, .notCharging: "Plugged in"
        }
    }

    public var detail: String {
        let time = minutes.map { $0 < 60 ? "\($0)m" : $0 % 60 == 0 ? "\($0 / 60)h" : "\($0 / 60)h \($0 % 60)m" }
        return switch state {
        case .onBattery: time.map { "\(percent)%, about \($0) left" } ?? "\(percent)%"
        case .charging: time.map { "\(percent)%, full in about \($0)" } ?? "\(percent)%, charging"
        case .full: "\(percent)%, fully charged"
        case .notCharging: "\(percent)%, not charging"
        }
    }
}
