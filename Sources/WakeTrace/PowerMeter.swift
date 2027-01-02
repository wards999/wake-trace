import IOKit.ps
import SwiftUI
import SleepCore

/// Follows the battery while the menu bar panel or the Summary page shows it. macOS says when it changes, so nothing runs in between.
@Observable
final class PowerMeter {
    /// Kept for as long as the app runs, because macOS holds on to it.
    static let shared = PowerMeter()

    /// Nil on a Mac without a battery.
    private(set) var now: PowerNow?
    @ObservationIgnored private var changes: CFRunLoopSource?
    enum Viewer { case panel, summary }
    @ObservationIgnored private var viewers: Set<Viewer> = []

    func start(for viewer: Viewer) {
        viewers.insert(viewer)
        read()
        guard changes == nil else { return }
        let me = Unmanaged.passUnretained(self).toOpaque()
        changes = IOPSNotificationCreateRunLoopSource({ me in
            guard let me else { return }
            Unmanaged<PowerMeter>.fromOpaque(me).takeUnretainedValue().read()
        }, me)?.takeRetainedValue()
        if let changes { CFRunLoopAddSource(CFRunLoopGetMain(), changes, .commonModes) }
    }

    func stop(for viewer: Viewer) {
        viewers.remove(viewer)
        guard viewers.isEmpty else { return }
        if let changes { CFRunLoopRemoveSource(CFRunLoopGetMain(), changes, .commonModes) }
        changes = nil
    }

    private func read() {
        let found = MacReader.battery()
        if found != now { now = found }
    }
}

extension PowerNow {
    var icon: String {
        switch state {
        case .charging: "battery.100percent.bolt"
        case .full, .notCharging: "powerplug.fill"
        case .onBattery:
            switch percent {
            case ..<13: "battery.0percent"
            case ..<38: "battery.25percent"
            case ..<63: "battery.50percent"
            case ..<88: "battery.75percent"
            default: "battery.100percent"
            }
        }
    }
}
