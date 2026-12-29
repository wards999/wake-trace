import SwiftUI
import SleepCore

/// The last week at a glance, beside the latest sleep in three figures.
struct WeekView: View {
    let days: [DayTimeline]
    let nights: [Night]
    let latest: Night?
    /// Opens the sleep at, or last before, this moment.
    let open: (Date) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 14) {
                    Text(days.count == 1 ? "1 day" : "Last \(days.count) days").font(.headline)
                    Spacer()
                    key("Asleep", Palette.asleep)
                    key("Awake", Palette.awake)
                    if days.contains(where: { !$0.charging.isEmpty }) {
                        key("Plugged in", Palette.battery, height: 4)
                    }
                    if days.contains(where: \.hasGaps) { key("Not recorded", .gray.opacity(0.25)) }
                }
                .lineLimit(1)
                .font(.caption)
                WeekBars(days: days, nights: nights, open: open)
            }
            if let latest { LatestSleep(night: latest).frame(width: 215) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(14)
    }

    private func key(_ name: String, _ color: Color, height: CGFloat = 10) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2.5).fill(color).frame(width: 12, height: height)
            Text(name).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LatestSleep: View {
    let night: Night

    var body: some View {
        VStack(spacing: 8) {
            tile("moon.zzz.fill", Palette.asleep, night.hours.map { ReportWriter.duration(Int($0 * 3600)) } ?? "Not recorded",
                 "Last sleep", help: "\(night.title), \(night.timeRange)")
            let battery = battery
            tile("battery.75percent", battery.color, battery.value, battery.detail, help: DrainRating.explanation)
            let wakes = night.backgroundWakes.count
            tile("bolt.fill", Palette.mac, "\(wakes)", wakes == 1 ? "Background wake" : "Background wakes",
                 help: "macOS woke by itself to do background work, with the screen off")
        }
    }

    private var battery: (value: String, detail: String, color: Color) {
        switch night.battery {
        case .drained(let from, let to): ("\(from - to)%", "Battery lost, \(from)% to \(to)%", night.rating?.color ?? Palette.battery)
        case .onMains: ("Plugged in", "Battery not used", Palette.battery)
        case .charged: ("Charged", "While asleep", Palette.battery)
        case .unknown: ("–", "Battery not recorded", .gray)
        }
    }

    private func tile(_ icon: String, _ color: Color, _ value: String, _ detail: String, help: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.title3).foregroundStyle(color).frame(width: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(value).font(.title3.weight(.semibold)).monospacedDigit()
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .background(color.opacity(0.14), in: .rect(cornerRadius: 10))
        .help(help)
        .accessibilityElement(children: .combine)
    }
}

/// A bar for each day, from midnight to midnight.
private struct WeekBars: View {
    let days: [DayTimeline]
    let nights: [Night]
    let open: (Date) -> Void
    @State private var pointed: CGPoint?

    private static let bar: CGFloat = 13, step: CGFloat = 18

    var body: some View {
        let height = Self.step * CGFloat(days.count)
        HStack(alignment: .top, spacing: 10) {
            column(days.map { $0.id.formatted(.dateTime.weekday(.abbreviated).day()) }, alignment: .leading)
            VStack(spacing: 2) {
                GeometryReader { space in
                    Canvas { context, size in
                        for (row, day) in days.enumerated() { draw(day, row: row, width: size.width, in: context) }
                    }
                    .contentShape(.rect)
                    .onContinuousHover { phase in
                        if case .active(let point) = phase { pointed = point } else { pointed = nil }
                    }
                    .onTapGesture { point in
                        if let here = moment(at: point, width: space.size.width) { open(here.date) }
                    }
                    .overlay(alignment: .topLeading) { box(width: space.size.width) }
                    #if SCREENSHOTS
                    .onAppear {
                        let part = UserDefaults.standard.double(forKey: "pointAtWeek")
                        if part > 0 { pointed = CGPoint(x: space.size.width * part, y: Self.step * 1.4) }
                    }
                    #endif
                }
                .frame(height: height)
                hours
            }
            VStack(alignment: .trailing, spacing: 2) {
                column(days.map(Self.awake), alignment: .trailing)
                Text("awake").font(.caption2)
            }
                .foregroundStyle(.secondary)
                .help("Time awake that day")
        }
        .font(.callout)
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Time awake each day")
        .accessibilityValue(days.map { "\($0.id.formatted(.dateTime.weekday(.wide))) \(Self.awake($0))" }.joined(separator: ", "))
    }

    /// To the minute, so a day spent asleep is "0m".
    private static func awake(_ day: DayTimeline) -> String {
        day.secondsAwake < 60 ? "0m" : ReportWriter.duration(day.secondsAwake)
    }

    private func column(_ texts: [String], alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            ForEach(Array(texts.enumerated()), id: \.offset) { Text($0.element).lineLimit(1).frame(height: Self.step) }
        }
        .fixedSize()
        // Lines the names up with the bars, which leave their space below.
        .offset(y: (Self.bar - Self.step) / 2)
    }

    private var hours: some View {
        HStack {
            // Written the way this Mac writes times.
            ForEach([0, 6, 12, 18, 24], id: \.self) { hour in
                Text(Calendar.current.startOfDay(for: Date(timeIntervalSince1970: 0)).addingTimeInterval(Double(hour % 24) * 3600)
                    .formatted(.dateTime.hour()))
                if hour < 24 { Spacer(minLength: 0) }
            }
        }
        .font(.caption2)
        .foregroundStyle(.secondary)
    }

    private func draw(_ day: DayTimeline, row: Int, width: CGFloat, in context: GraphicsContext) {
        let top = CGFloat(row) * Self.step
        let track = Path(roundedRect: CGRect(x: 0, y: top, width: max(3, width * day.position(of: day.recordedEnd)), height: Self.bar), cornerRadius: 4)
        context.fill(track, with: .color(.gray.opacity(0.2)))
        var bar = context
        bar.clip(to: track)
        func fill(_ start: Date, _ end: Date, _ color: Color, from y: CGFloat, height: CGFloat, least: CGFloat) {
            let x = width * day.position(of: start)
            bar.fill(Path(CGRect(x: x, y: y, width: max(least, width * day.position(of: end) - x), height: height)), with: .color(color))
        }
        for part in day.parts where part.isAsleep { fill(part.start, part.end, Palette.asleep, from: top, height: Self.bar, least: 0) }
        // On top, and never too thin to see.
        for part in day.parts where !part.isAsleep { fill(part.start, part.end, Palette.awake, from: top, height: Self.bar, least: 2.5) }
        for part in day.charging { fill(part.start, part.end, Palette.battery, from: top + Self.bar - 4, height: 4, least: 0) }
    }

    private func moment(at point: CGPoint, width: CGFloat) -> (day: DayTimeline, row: Int, date: Date)? {
        let row = Int(point.y / Self.step)
        guard width > 0, point.x >= 0, point.x <= width, point.y >= 0, days.indices.contains(row) else { return nil }
        let day = days[row]
        let date = day.id.addingTimeInterval(day.end.timeIntervalSince(day.id) * point.x / width)
        return date <= day.recordedEnd ? (day, row, date) : nil
    }

    /// What was happening under the pointer.
    @ViewBuilder private func box(width: CGFloat) -> some View {
        if let pointed, let here = moment(at: pointed, width: width) {
            let part = here.day.part(at: here.date)
            let night = part?.isAsleep == true ? nights.last { $0.start <= here.date } : nil
            let onLeft = pointed.x < width / 2
            VStack(alignment: .leading, spacing: 3) {
                Label(part.map { $0.isAsleep ? "Asleep" : "Awake" } ?? "Not recorded",
                      systemImage: part.map { $0.isAsleep ? "moon.zzz.fill" : "sun.max.fill" } ?? "questionmark")
                    .font(.headline)
                    .foregroundStyle(part.map { $0.isAsleep ? Palette.asleep : Palette.awake } ?? .gray)
                if let night {
                    Text(night.timeRange)
                    Text(NightText.battery(night)).foregroundStyle(.secondary)
                    Text(NightText.wakes(night.backgroundWakes.count)).foregroundStyle(.secondary)
                } else if let part {
                    Text(TimeSpan(part.start, part.end).times)
                    Text(ReportWriter.duration(Int(part.end.timeIntervalSince(part.start)))).foregroundStyle(.secondary)
                } else {
                    Text(here.date.formatted(date: .omitted, time: .shortened)).foregroundStyle(.secondary)
                }
            }
            .padding(10)
            .background(.background, in: .rect(cornerRadius: 10))
            .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(.quaternary) }
            .shadow(color: .black.opacity(0.18), radius: 10, y: 3)
            .fixedSize()
            .frame(width: max(0, onLeft ? width - pointed.x - 14 : pointed.x - 14), alignment: onLeft ? .leading : .trailing)
            // Below the day it describes, over the page beneath if need be.
            .offset(x: onLeft ? pointed.x + 14 : 0, y: CGFloat(here.row) * Self.step + Self.bar + 4)
            .allowsHitTesting(false)
        }
    }
}
