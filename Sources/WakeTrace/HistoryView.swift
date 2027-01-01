import SwiftUI
import SleepCore

struct HistoryView: View {
    let model: AppModel
    @AppStorage("historyView") private var layout = Layout.events
    /// Limits the events to one week or month, chosen from the summary.
    @State private var period: Period?
    @State private var show = Show.all
    @State private var category: CauseCategory?
    @State private var search = ""
    @State private var selection: SleepEvent.ID?
    /// Runs of background wakes shown in full.
    @State private var opened: Set<Int> = []

    enum Layout: String, CaseIterable, Identifiable {
        case events = "Events", weeks = "Weeks", months = "Months"
        var id: String { rawValue }
        var length: Calendar.Component? { [.weeks: .weekOfYear, .months: .month][self] }

        func title(_ span: DateInterval) -> String {
            self == .months ? span.start.formatted(.dateTime.month(.wide).year())
                : (span.start..<span.end.addingTimeInterval(-1)).formatted(date: .abbreviated, time: .omitted)
        }
    }

    struct Period {
        let title: String
        let summary: PeriodSummary
    }

    enum Show: String, CaseIterable, Identifiable {
        case all = "Everything", background = "Background wakes", full = "Full wakes", sleeps = "Sleep"
        var id: String { rawValue }

        func includes(_ event: SleepEvent) -> Bool {
            switch self {
            case .all: true
            case .background: event.kind == .darkWake
            case .full: event.kind == .fullWake
            case .sleeps: event.kind == .sleep
            }
        }
    }

    /// Newest first.
    private var events: [SleepEvent] {
        let newestFirst: [SleepEvent] = HistoryDay.listed(model.history.events).reversed()
        return newestFirst.filter { period?.summary.contains($0.date) ?? true }.filter(matches)
    }

    /// Someone looking for something wants to see all of it.
    private var isFiltered: Bool { show != .all || category != nil || !search.isEmpty }

    private func matches(_ event: SleepEvent) -> Bool {
        guard show.includes(event) else { return false }
        if let category, event.cause.category != category { return false }
        if search.isEmpty { return true }
        let searched: [String?] = [event.cause.title, event.rawCause, event.request?.process, event.request?.info]
        return searched.compactMap { $0 }.contains { $0.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        VStack(spacing: 0) {
            controls
            Divider()
            Group {
                if let length = layout.length { summary(by: length) } else { content }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            footer
        }
        .navigationTitle("History")
        .navigationSubtitle(model.source.label)
        .searchable(text: $search, prompt: "Search causes")
        .onChange(of: model.source) { (selection, period, opened) = (nil, nil, []) }
        // Reading the log again can number the events differently.
        .onChange(of: model.history.events.first?.date) { (selection, opened) = (nil, []) }
        // The summary can't be searched, so show what was found.
        .onChange(of: search) { if !search.isEmpty { layout = .events } }
        #if SCREENSHOTS
        .onChange(of: model.nights.count, initial: true) {
            guard UserDefaults.standard.bool(forKey: "showPeriod"),
                  let row = PeriodSummary.list(events: model.history.events, nights: model.nights, by: .weekOfYear).last else { return }
            showEvents(in: row)
        }
        #endif
        .onChange(of: model.historyRequest, initial: true) {
            switch model.historyRequest {
            case .backgroundWakes: (layout, show, category, search, period) = (.events, .background, nil, "", nil)
            case .layout(let name): (layout, period) = (Layout(rawValue: name) ?? .events, nil)
            case nil: return
            }
            model.historyRequest = nil
        }
        .onChange(of: layout) { if layout != .events { (selection, period) = (nil, nil) } }
    }

    private func summary(by length: Calendar.Component) -> some View {
        let rows = PeriodSummary.list(events: model.history.events, nights: model.nights, by: length)
        return LogStateView(model: model, isEmpty: rows.isEmpty,
                            emptyText: "The log had no sleep history in it. Try again after the Mac has slept, or open the example.") {
            Table(rows) {
                TableColumn(length == .month ? "Month" : "Week") { Text(layout.title($0.span)) }
                    .width(min: 150, ideal: 180)
                TableColumn("Time asleep") { Text(ReportWriter.duration($0.secondsAsleep)) }
                    .width(min: 75, ideal: 85)
                TableColumn("Background wakes") { Text("\($0.backgroundWakes)") }
                    .width(min: 110, ideal: 115)
                TableColumn("Full wakes") { Text("\($0.fullWakes)") }
                    .width(min: 65, ideal: 70)
                TableColumn("Battery") { Text(Self.battery($0)) }
                    .width(min: 85, ideal: 95)
                TableColumn("Most common cause") { Text(Self.mainCause($0)).help(Self.mainCause($0)) }
                    .width(min: 130, ideal: 200)
                TableColumn("") { row in
                    Button("Show Events") { showEvents(in: row) }.buttonStyle(.link)
                }
                .width(min: 85, ideal: 90)
            }
        }
    }

    private func showEvents(in row: PeriodSummary) {
        let title = layout.title(row.span)
        model.follow(.history, historyLayout: layout.rawValue)
        (show, category, search) = (.all, nil, "")
        layout = .events
        period = Period(title: title, summary: row)
    }

    private static func battery(_ row: PeriodSummary) -> String {
        row.percentPerHour.map { "\($0.formatted(.number.precision(.fractionLength(1))))% an hour" } ?? "–"
    }

    private static func mainCause(_ row: PeriodSummary) -> String {
        row.causes.first.map { "\($0.wakes)× \($0.cause.title)" } ?? "–"
    }

    private var content: some View {
        let events = events
        return VStack(spacing: 0) {
            LogStateView(model: model, isEmpty: events.isEmpty,
                         emptyText: model.history.events.isEmpty
                            ? "The log had no sleep history in it. Try again after the Mac has slept, or open the example."
                            : "Nothing matches. Change the filters or clear the search.") {
                list(HistoryDay.list(events, folding: !isFiltered, opened: opened))
                if let id = selection, let event = events.first(where: { $0.id == id }) {
                    Divider()
                    EventDetail(event: event)
                }
            }
        }
    }

    private var controls: some View {
        HStack {
            Picker("View", selection: $layout) {
                ForEach(Layout.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .fixedSize()
            if layout == .events {
                Picker("Show", selection: $show) {
                    ForEach(Show.allCases) { Text($0.rawValue).tag($0) }
                }
                Picker("Cause", selection: $category) {
                    Text("Any cause").tag(CauseCategory?.none)
                    ForEach(CauseCategory.allCases) { Text($0.rawValue).tag(CauseCategory?.some($0)) }
                }
                if let period {
                    Button { self.period = nil } label: { Label(period.title, systemImage: "xmark.circle.fill") }
                        .help("Show events from every date")
                }
            }
            Spacer()
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(12)
    }

    private func list(_ days: [HistoryDay]) -> some View {
        let nights = Dictionary(model.nights.map { ($0.id, $0) }) { first, _ in first }
        // Beside only some of a day's wakes, the whole day's total would look wrong.
        let totals = category == nil && search.isEmpty ? DayTotal.byDay(model.history) : [:]
        return List(selection: $selection) {
            ForEach(days) { day in
                SwiftUI.Section {
                    ForEach(day.entries) { entry in
                        switch entry {
                        case .event(let event): EventRow(event: event, then: then(event, nights[event.id])).tag(event.id)
                        case .more(let run, let count, let isOpen): more(day, run: run, count: count, isOpen: isOpen)
                        }
                    }
                } header: {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(day.id.formatted(.dateTime.weekday(.wide).day().month(.wide).year()))
                            .font(.headline).foregroundStyle(.primary).layoutPriority(1)
                        if let total = totals[day.id]?.text {
                            Text(total).font(.callout).foregroundStyle(.secondary).monospacedDigit().help(total)
                        }
                    }
                    .lineLimit(1)
                }
            }
        }
    }

    private func more(_ day: HistoryDay, run: Int, count: Int, isOpen: Bool) -> some View {
        HStack(spacing: 12) {
            if day.isOnlyBackground, !isOpen {
                let isAsleepAllDay = model.nights.contains { $0.start <= day.id && ($0.events.last?.date ?? $0.start) >= day.end }
                IconTile("moon.zzz.fill", Palette.asleep)
                if isAsleepAllDay { Text("Asleep all day").fontWeight(.medium) }
            }
            Button(isOpen ? "Show Fewer" : "Show \(count) \(day.isOnlyBackground ? "" : "More ")Background Wakes") {
                if isOpen { opened.remove(run) } else { opened.insert(run) }
            }
            .buttonStyle(.link)
        }
        .padding(.vertical, 3)
        .selectionDisabled()
    }

    /// What came next: "asleep 49h 47m" or "awake 8s".
    private func then(_ event: SleepEvent, _ night: Night?) -> String {
        if event.kind == .sleep {
            // The whole sleep, not just the part before its first background wake.
            if let night { return night.hours.map { "asleep " + ReportWriter.duration(Int($0 * 3600)) } ?? "" }
            return event.duration.map { "asleep " + ReportWriter.exactDuration($0) } ?? ""
        }
        return event.isWake ? event.duration.map { "awake " + ReportWriter.exactDuration($0) } ?? "" : ""
    }

    private var footer: some View {
        HStack {
            Text(layout == .events ? counts : "Battery is the loss during sleep of an hour or more. Weeks and months may be incomplete at either end.")
            Spacer()
            if !model.history.unrecognised.isEmpty {
                Label("\(model.history.unrecognised.count) lines not understood", systemImage: "exclamationmark.triangle")
                    .help(model.history.unrecognised.prefix(5).joined(separator: "\n"))
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var counts: String {
        let events = model.history.events.filter { period?.summary.contains($0.date) ?? true }
        func count(_ kind: EventKind) -> Int { events.filter { $0.kind == kind }.count }
        // Going back to sleep after a background wake is the same sleep, as on the other pages.
        let sleeps = model.nights.filter { period?.summary.contains($0.start) ?? true }.count
        return "\(sleeps) \(sleeps == 1 ? "sleep" : "sleeps") · \(count(.darkWake)) background wakes · \(count(.fullWake)) full wakes"
    }
}

private struct EventRow: View {
    let event: SleepEvent
    let then: String

    private var tile: IconTile {
        switch event.kind {
        case .sleep: IconTile("moon.zzz.fill", Palette.asleep)
        case .fullWake: IconTile("sun.max.fill", Palette.awake)
        case .darkWake: IconTile(event.cause.category == .user ? "bolt.fill" : event.cause.category.icon, Palette.mac)
        case .failure: IconTile("exclamationmark.triangle.fill", Palette.problem)
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            tile
            Text(event.date.formatted(date: .omitted, time: .shortened))
                .foregroundStyle(.secondary).frame(width: 66, alignment: .leading)
            if event.kind == .darkWake {
                Text(event.cause.title)
            } else {
                Text("\(Text(event.title).fontWeight(.semibold))  \(Text(event.cause.title).foregroundStyle(.secondary))")
            }
            Spacer(minLength: 8)
            Text(then)
                .fontWeight(event.kind == .darkWake && (event.duration ?? 0) >= Night.longWake ? .semibold : .regular)
                .foregroundStyle(.secondary)
            Text(event.charge.map { "\($0)%" } ?? "–").frame(width: 42, alignment: .trailing)
            Image(systemName: "powerplug.fill").font(.caption).foregroundStyle(Palette.battery)
                .opacity(event.powerSource == "AC" ? 1 : 0)
                .help("Plugged in")
                .accessibilityLabel("Plugged in").accessibilityHidden(event.powerSource != "AC")
        }
        .lineLimit(1)
        .monospacedDigit()
        .padding(.vertical, 3)
        .help(event.kind == .darkWake ? "Background wake: \(event.cause.explanation)" : event.cause.explanation)
        .accessibilityElement(children: .combine)
    }
}

private struct EventDetail: View {
    let event: SleepEvent

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(event.cause.title).font(.headline)
                    Spacer()
                    Text("\(event.title), \(event.date.formatted(date: .abbreviated, time: .standard))").foregroundStyle(.secondary)
                }
                Text(event.cause.explanation)
                if let request = event.request {
                    Text("Booked by \(request.process) (\(request.request))" + (request.info.map { ": \($0)" } ?? ""))
                }
                Text("What macOS recorded").font(.caption).foregroundStyle(.secondary)
                Text(event.rawMessage + (event.wakeDetails.map { "\n" + $0 } ?? ""))
                    .font(.caption.monospaced()).textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
        }
        .frame(height: 150)
    }
}
