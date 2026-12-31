import AppKit

/// The app icon's magnifying glass and pulse as a one-colour symbol, which macOS tints to suit the menu bar.
@MainActor
enum MenuBarIcon {
    static let image: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            NSColor.black.setStroke()
            let rim = NSBezierPath(ovalIn: NSRect(x: 1.5, y: 1.5, width: 12.5, height: 12.5))
            rim.lineWidth = 1.5
            rim.stroke()

            let handle = NSBezierPath()
            handle.move(to: NSPoint(x: 12.6, y: 12.6))
            handle.line(to: NSPoint(x: 16.4, y: 16.4))
            handle.lineWidth = 2.1
            handle.lineCapStyle = .round
            handle.stroke()

            let pulse = NSBezierPath()
            pulse.move(to: NSPoint(x: 4, y: 8.6))
            for (x, y) in [(5.9, 8.6), (7.3, 5), (8.9, 10.9), (9.9, 8.6), (11.5, 8.6)] { pulse.line(to: NSPoint(x: x, y: y)) }
            pulse.lineWidth = 1.2
            pulse.lineCapStyle = .round
            pulse.lineJoinStyle = .round
            pulse.stroke()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Wake Trace"
        return image
    }()
}
