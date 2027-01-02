import SwiftUI
import SleepCore

/// Is this Mac sleeping well and, if not, where to look.
struct SummaryView: View {
    let model: AppModel

    var body: some View {
        LogStateView(model: model, isEmpty: false, emptyText: "") {
            ScrollView {
                VStack(spacing: 12) {
                    if let power = PowerMeter.shared.now { PowerStrip(power: power) { model.follow(.battery) } }
                    if let health = model.health { Verdict(health: health) { model.show($0) } }
                    if let latest = model.visibleNights.last {
                        LatestSleep(night: latest, model: model)
                    } else {
                        Text("Your sleeps appear here once this Mac has slept for an hour or more. You can also open the example from the folder menu.")
                            .foregroundStyle(.secondary).padding(20)
                    }
                    let days = DayTimeline.week(history: model.history, nights: model.nights, now: model.source == .thisMac ? Date() : nil)
                    if !days.isEmpty {
                        WeekView(days: days, nights: model.nights) { model.showSleep(at: $0) }
                            .zIndex(1) // Its box can reach over the cards.
                    }
                    cards
                }
                .padding(16)
            }
            .remembersScroll(model)
        }
        .navigationTitle("Summary")
        .navigationSubtitle(model.source.label)
        .onAppear {
            model.refreshStatus()
            PowerMeter.shared.start(for: .summary)
        }
        .onDisappear { PowerMeter.shared.stop(for: .summary) }
    }

    private var cards: some View {
        HStack(spacing: 12) {
            let causes = RepeatCause.find(in: model.sleeps(inLast: 7))
            // One to look at comes before one that is only common.
            let cause = causes.first(where: \.isRepeatOffender) ?? causes.first
            card("What wakes it most", cause?.tally.cause.category.icon ?? "bolt.fill", cause?.tally.cause.category.color ?? Palette.mac,
                 cause?.tally.cause.title ?? "No background wakes",
                 cause.map { $0.isRoutine ? "Normal macOS upkeep" : "In \($0.nightsSeen) of \($0.nightsTotal) sleeps this week" } ?? "In the last 7 days",
                 badge: cause?.isRepeatOffender == true ? "Repeat offender" : nil, opens: .repeats)
            let awake = model.awakeLines
            card("Awake now", "cup.and.saucer.fill", Palette.awake, awake[0], awake.count > 1 ? awake[1] : "", opens: .awake)
            let next = ScheduledEvent.nextWake(in: model.schedule, after: Date())
            card("Next scheduled wake", "calendar.badge.clock", Palette.mac,
                 model.settingsError != nil ? "Couldn't be read" : next.map { $0.date.map { ScheduleView.dates.string(from: $0) } ?? "Repeats" } ?? "Nothing scheduled",
                 next.map { $0.date == nil ? $0.notes.first ?? "" : $0.title } ?? "", opens: .schedule)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The whole card opens the page with the rest of it.
    private func card(_ title: String, _ icon: String, _ color: Color, _ text: String, _ detail: String,
                      badge: String? = nil, opens page: Section) -> some View {
        Button { model.follow(page) } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    IconTile(icon, color)
                    Text(title).font(.callout).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Chevron()
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(text).font(.headline)
                    if !detail.isEmpty { Text(detail).font(.callout).foregroundStyle(.secondary) }
                }
                .lineLimit(2)
                if let badge { Badge(badge, Palette.attention) }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(.quaternary.opacity(0.4), in: .rect(cornerRadius: 12))
            .contentShape(.rect)
        }
        .buttonStyle(TileButtonStyle())
        .help("Open \(page.rawValue)")
    }
}

/// What the Mac is running on now, as in the menu bar panel.
private struct PowerStrip: View {
    let power: PowerNow
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                IconTile(power.icon, Palette.battery)
                Text(power.title).font(.headline)
                Text(power.detail).foregroundStyle(.secondary).monospacedDigit()
                Spacer(minLength: 0)
                Chevron()
            }
            .padding(.horizontal, 14).padding(.vertical, 9)
            .background(Palette.battery.opacity(0.14), in: .rect(cornerRadius: 12))
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(TileButtonStyle())
        .help("Open Battery")
    }
}

private struct Verdict: View {
    let health: HealthCheck
    let show: (SleepCard.ID) -> Void

    var body: some View {
        HStack(spacing: 16) {
            Image(systemName: health.level.icon).font(.system(size: 38)).foregroundStyle(health.level.color).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(health.level.rawValue).font(.title2.weight(.semibold))
                Text(health.detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if let card = health.card { Button("Show Details") { show(card) }.controlSize(.large) }
        }
        .padding(16)
        .background(health.level.color.opacity(0.14), in: .rect(cornerRadius: 12))
    }
}

private struct Chevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
    }
}

/// Lights up under the pointer, so it is clear that the whole tile can be clicked.
private struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Tile(label: configuration.label, isPressed: configuration.isPressed) }

    private struct Tile: View {
        let label: Configuration.Label
        let isPressed: Bool
        @State private var isPointedAt = false

        var body: some View {
            label
                .overlay {
                    RoundedRectangle(cornerRadius: 12).fill(.primary.opacity(isPressed ? 0.12 : isPointedAt ? 0.06 : 0))
                        .allowsHitTesting(false)
                }
                .contentShape(.rect(cornerRadius: 12))
                .onHover { isPointedAt = $0 }
        }
    }
}

/// The last sleep in three figures. Each opens the page that says more about it.
private struct LatestSleep: View {
    let night: Night
    let model: AppModel

    var body: some View {
        HStack(spacing: 12) {
            tile("Last sleep", "moon.zzz.fill", Palette.asleep, night.hours.map { ReportWriter.duration(Int($0 * 3600)) } ?? "Not recorded",
                 night.timeRange, help: "Open this sleep") { model.show(SleepCard.night(night).id) }
            let battery = battery
            tile(battery.title, "battery.75percent", battery.color, battery.value, battery.detail, showsRating: true,
                 help: "Open Battery") { model.follow(.battery) }
            tile("Background wakes", "bolt.fill", Palette.mac, "\(night.backgroundWakes.count)",
                 night.wakesPerHour.map { "\(rate($0)) an hour" } ?? "macOS woke by itself",
                 help: "See each background wake in History") { model.showBackgroundWakes() }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func tile(_ title: String, _ icon: String, _ color: Color, _ value: String, _ detail: String,
                      showsRating: Bool = false, help: String, open: @escaping () -> Void) -> some View {
        Button(action: open) {
            StatTile(title: title, icon: icon, color: color, value: value, detail: detail) {
                if showsRating { RatingBadge(night: night) }
                Chevron()
            }
        }
        .buttonStyle(TileButtonStyle())
        .help(help)
    }

    private var battery: (title: String, value: String, detail: String, color: Color) {
        switch night.battery {
        case .drained(let from, let to):
            ("Battery lost", "\(from - to)%", "\(from)% to \(to)%" + (night.percentPerHour.map { ", \(rate($0))% an hour" } ?? ""),
             night.rating?.color ?? Palette.battery)
        case .onMains: ("Battery", "Plugged in", "Not used", Palette.battery)
        case .charged: ("Battery", "Charged", "During this sleep", Palette.battery)
        case .unknown: ("Battery", "–", "Not recorded", .gray)
        }
    }

    private func rate(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }
}
