import SwiftUI
import SleepCore

/// Where a link was clicked, so Back can return there.
struct Place {
    let section: Section
    let card: SleepCard.ID?
    /// Whether History showed events, weeks or months.
    let historyLayout: String?
    let scroll: CGFloat
}

/// What History should show next. It clears this once it has.
enum HistoryRequest: Equatable {
    case backgroundWakes, layout(String)
}

extension AppModel {
    /// Opens a page from a link on this one, so Back can undo it.
    func follow(_ page: Section, historyLayout: String? = nil) {
        trail.append(Place(section: section ?? .summary, card: selectedCard, historyLayout: historyLayout, scroll: scroll))
        scroll = 0
        section = page
    }

    /// Opens a page from the sidebar, which starts afresh.
    func open(_ page: Section) {
        // The list repeats the page a link has just opened. That isn't a click.
        guard page != section else { return }
        trail = []
        scroll = 0
        section = page
    }

    func goBack() {
        guard let place = trail.popLast() else { return }
        scroll = place.scroll
        selectedCard = place.card
        section = place.section
        if let layout = place.historyLayout { historyRequest = .layout(layout) }
    }
}

/// In the View menu, with the usual Mac shortcut.
struct BackCommand: View {
    let model: AppModel

    var body: some View {
        // Never disabled: macOS was slow to enable it again, and then ignored the shortcut.
        Button("Back") { model.goBack() }.keyboardShortcut("[")
    }
}

/// Keeps how far down the page is, and starts there after going back.
private struct RemembersScroll: ViewModifier {
    let model: AppModel
    @State private var position: ScrollPosition

    init(model: AppModel) {
        self.model = model
        _position = State(initialValue: model.scroll > 0 ? ScrollPosition(y: model.scroll) : ScrollPosition(idType: Never.self))
    }

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { model.scroll = $1 }
    }
}

extension View {
    func remembersScroll(_ model: AppModel) -> some View { modifier(RemembersScroll(model: model)) }
}

#if SCREENSHOTS
extension AppModel {
    /// Build machines only: follows links, then goes back with the real shortcut, and reports each step.
    func testBack() async {
        try? await Task.sleep(for: .seconds(3)) // Until the window is there.
        let window = NSApp.windows.first { $0.styleMask.contains(.closable) }
        let frame = window?.frame
        func say(_ text: String) { FileHandle.standardError.write(Data("BACK: \(text)\n".utf8)) }
        func check(_ name: String, _ passed: Bool) {
            say("\(passed ? "ok" : "FAILED"): \(name) [\(section?.rawValue ?? "-"), \(trail.count) to go back, scroll \(Int(scroll))]")
        }
        func wait() async { try? await Task.sleep(for: .seconds(1)) }
        func pressBack() async {
            let key = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command, timestamp: 0, windowNumber: 0,
                                       context: nil, characters: "[", charactersIgnoringModifiers: "[", isARepeat: false, keyCode: 33)
            var handled = false
            if let key, let menu = NSApp.mainMenu { handled = menu.performKeyEquivalent(with: key) }
            say("shortcut handled \(handled), active \(NSApp.isActive)")
            for menu in NSApp.mainMenu?.items ?? [] {
                for item in menu.submenu?.items ?? [] where item.title == "Back" || item.keyEquivalent == "[" {
                    say("menu \(menu.title) > \(item.title), key \(item.keyEquivalent), enabled \(item.isEnabled)")
                }
            }
            await wait()
        }
        func scrollDown() async {
            func all(_ view: NSView) -> [NSView] { [view] + view.subviews.flatMap(all) }
            window?.setContentSize(NSSize(width: 900, height: 480))
            await wait()
            var views: [NSView] = []
            if let content = window?.contentView { views = all(content) }
            var page: NSScrollView?
            for view in views {
                guard let scroller = view as? NSScrollView else { continue }
                let height = scroller.documentView?.frame.height ?? 0
                say("scroll view \(scroller.frame.size) holding height \(height)")
                if height > scroller.contentView.bounds.height, scroller.frame.width > page?.frame.width ?? 0 { page = scroller }
            }
            say("window \(window?.frame.size ?? .zero)")
            if let page {
                page.contentView.scroll(to: NSPoint(x: 0, y: page.contentView.bounds.minY + 60))
                page.reflectScrolledClipView(page.contentView)
            }
            await wait()
        }

        check("nothing to go back to at first", trail.isEmpty)
        await pressBack()
        check("the shortcut does nothing then", section == .summary && trail.isEmpty)

        await scrollDown()
        let place = scroll
        check("scrolled down", place > 0)
        follow(.repeats); await wait()
        check("a link adds a step", section == .repeats && trail.count == 1)
        await pressBack()
        check("back on Summary in the same place", section == .summary && trail.isEmpty && abs(scroll - place) < 2)

        follow(.battery); await wait()
        open(.battery)
        check("the sidebar repeating the page is not a click", trail.count == 1)
        open(.schedule); await wait()
        check("the sidebar starts afresh", section == .schedule && trail.isEmpty)

        open(.battery); await wait()
        let card = cards.first?.id
        if let card { show(card) }
        await wait()
        follow(.settings); await wait()
        check("two links, two steps", section == .settings && trail.count == 2)
        await pressBack()
        check("one step back, same sleep", section == .nights && selectedCard == card && trail.count == 1)
        await pressBack()
        check("two steps back", section == .battery && trail.isEmpty)

        if let card { show(card, isLink: false) }
        check("the menu bar panel starts afresh", section == .nights && trail.isEmpty)

        // `-showPeriod YES` makes History follow its own Show Events link as it opens.
        UserDefaults.standard.set("Weeks", forKey: "historyView")
        open(.history); await wait()
        let layout = { UserDefaults.standard.string(forKey: "historyView") }
        check("Show Events adds a step", layout() == "Events" && trail.count == 1)
        await pressBack()
        check("back to the weeks", section == .history && layout() == "Weeks" && trail.isEmpty)
        UserDefaults.standard.removeObject(forKey: "historyView")
        if let frame { window?.setFrame(frame, display: true) } // macOS remembers it.
        say("finished")
    }
}
#endif
