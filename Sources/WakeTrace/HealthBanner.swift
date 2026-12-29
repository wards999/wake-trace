import SwiftUI
import SleepCore

extension HealthCheck.Level {
    var icon: String {
        switch self {
        case .unknown: "hourglass"
        case .normal: "checkmark.circle.fill"
        case .look: "eye.circle.fill"
        case .wrong: "exclamationmark.triangle.fill"
        }
    }

    var color: Color {
        switch self {
        case .unknown: .gray
        case .normal: Palette.battery
        case .look: Palette.attention
        case .wrong: Palette.problem
        }
    }
}

/// The verdict, for the menu bar panel.
struct HealthBanner: View {
    let health: HealthCheck
    let show: (SleepCard.ID) -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: health.level.icon).font(.title3).foregroundStyle(health.level.color).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(health.level.rawValue).font(.headline)
                Text(health.detail).font(.callout).foregroundStyle(.secondary)
                if let card = health.card { Button("Show Details") { show(card) }.padding(.top, 4) }
            }
            Spacer(minLength: 0)
        }
    }
}
