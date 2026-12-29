import SwiftUI
import SleepCore

/// Each colour means one thing on every page. These are Apple's own, so they suit light, dark and high contrast.
enum Palette {
    static let asleep = Color.indigo
    static let awake = Color.orange
    static let battery = Color.green
    /// Work macOS does by itself.
    static let mac = Color.blue
    static let attention = Color.yellow
    static let problem = Color.red
}

extension DrainRating {
    var color: Color {
        switch self {
        case .low: Palette.battery
        case .medium: Palette.attention
        case .high: Palette.problem
        }
    }
}

extension CauseCategory {
    var icon: String {
        switch self {
        case .user: "sun.max.fill"
        case .timer: "clock.fill"
        case .powerNap: "arrow.triangle.2.circlepath"
        case .network: "wifi"
        case .bluetooth: "dot.radiowaves.left.and.right"
        case .power: "powerplug.fill"
        case .system: "gearshape.fill"
        case .unknown: "questionmark"
        }
    }

    var color: Color { self == .user ? Palette.awake : self == .unknown ? .gray : Palette.mac }
}

struct IconTile: View {
    let icon: String
    let color: Color
    var size: CGFloat = 26

    init(_ icon: String, _ color: Color, size: CGFloat = 26) { (self.icon, self.color, self.size) = (icon, color, size) }

    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: size, height: size)
            .background(color.opacity(0.16), in: .rect(cornerRadius: size * 0.28))
            .accessibilityHidden(true)
    }
}

/// Yellow text can't be read on white, so only the icon is coloured.
struct WarningLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Label { Text(text) } icon: {
            Image(systemName: "exclamationmark.triangle.fill").symbolRenderingMode(.multicolor)
        }
    }
}

/// One figure on its own colour.
struct StatTile<Extra: View>: View {
    let title: String
    let icon: String
    let color: Color
    let value: String
    let detail: String
    /// Shown opposite the title.
    @ViewBuilder let badge: Extra

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label { Text(title).foregroundStyle(.secondary) } icon: { Image(systemName: icon).foregroundStyle(color) }.font(.callout)
                Spacer(minLength: 4)
                badge
            }
            Text(value).font(.title2.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(color.opacity(0.14), in: .rect(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }
}
