import AppKit
import SwiftUI

// The card a sidebar row puts up beside the column once the pointer rests
// on it, as Ardia's does: the tab's icon and title, its site, and Pin,
// Bookmark and Split under them, the title's line level with the row. It
// waits 0.8 s, as Ardia's, and fades in over a tenth of a second without
// growing. The pointer can cross onto it and use it; it goes 0.16 s after
// the pointer has left both. Moving down the rows while it is up takes it
// along after a short pause (Ardia waits the full 0.8 s again), so a pointer
// crossing other rows on its way to the card doesn't move it.
//
// It stands in for Search's glance (PinPreview) on the rows while it is on;
// the pinned squares keep the glance.
@MainActor
enum TabHoverCard {
    nonisolated static let key = "tabs.hoverCard"

    static var wanted: Bool {
        get { Store.settings.object(forKey: key) as? Bool ?? true }
        set {
            Store.settings.set(newValue, forKey: key)
            if !newValue { hide() }
        }
    }

    /// The rest before the first card, and the pause before it goes.
    static let firstDelay: TimeInterval = 0.8
    static let nextDelay: TimeInterval = 0.14
    static let leaveDelay: TimeInterval = 0.16
    static let fade: TimeInterval = 0.1
    static let curve = CAMediaTimingFunction(controlPoints: 0.25, 0.46, 0.45, 0.94)
    /// From the row's edge to the card's.
    static let gap: CGFloat = 10
    static let width: CGFloat = 264
    static let padding: CGFloat = 10
    static let header: CGFloat = 18
    /// Room around the card for its shadow, inside the panel.
    static let margin: CGFloat = 24

    private static var panel: NSPanel?
    private static weak var shownTab: Tab?
    private static weak var shownBrowser: Browser?
    private static var waiting: DispatchWorkItem?
    private static var leaving: DispatchWorkItem?
    private static var overCard = false
    private static var monitor: Any?
    private static var resign: Any?
    private static let model = Model()

    static var isShown: Bool { panel != nil }

    /// Whether the rows hand their hover here rather than to Search's glance.
    static func on(_ prefs: Preferences) -> Bool { wanted && prefs.sidebar && !prefs.sideIcons }

    final class Model: ObservableObject {
        @Published var tab: Tab?
        weak var browser: Browser?
        /// Ticks when the card moves to another row, so it pops in again.
        @Published var turn = 0
    }

    // MARK: - hover

    /// Where each row is in its window (SwiftUI's global space), as the rows
    /// say it (Row).
    private static var rows: [Tab.ID: CGRect] = [:]

    static func hover(_ on: Bool, tab: Tab, in browser: Browser) {
        guard Self.on(browser.prefs) else { return }
        waiting?.cancel()
        waiting = nil
        guard on else {
            leave()
            return
        }
        leaving?.cancel()
        leaving = nil
        let delay = panel == nil ? firstDelay : nextDelay
        let work = DispatchWorkItem { [weak tab, weak browser] in
            MainActor.assumeIsolated {
                guard let tab, let browser, let row = rows[tab.id] else { return }
                show(tab, in: browser, row: row)
            }
        }
        waiting = work
        if delay == 0 { work.perform() } else { DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work) }
    }

    private static func leave() {
        leaving?.cancel()
        let away = DispatchWorkItem { MainActor.assumeIsolated { if !overCard { hide() } } }
        leaving = away
        DispatchQueue.main.asyncAfter(deadline: .now() + leaveDelay, execute: away)
    }

    fileprivate static func pointerOnCard(_ on: Bool) {
        overCard = on
        if on {
            leaving?.cancel()
            leaving = nil
        } else {
            leave()
        }
    }

    static func refusal(_ tab: Tab, in browser: Browser) -> String? {
        if !on(browser.prefs) { return "off" }
        if browser.editingTab == tab.id || browser.editingPin == tab.id { return "being renamed" }
        if !Store.testing, NSEvent.pressedMouseButtons != 0 { return "a button is down" }
        guard let window = browser.window, Store.testing || (window.isVisible && window.isKeyWindow && NSApp.isActive) else {
            return "window not in front"
        }
        return nil
    }

    private static func show(_ tab: Tab, in browser: Browser, row: CGRect) {
        guard refusal(tab, in: browser) == nil, let window = browser.window, let content = window.contentView else { return }
        let inWindow = content.isFlipped ? row
            : CGRect(x: row.minX, y: content.bounds.height - row.maxY, width: row.width, height: row.height)
        let onScreen = window.convertToScreen(content.convert(inWindow, to: nil))
        let moving = panel != nil && shownBrowser === browser
        if !moving { hide() }
        shownTab = tab
        shownBrowser = browser
        model.browser = browser
        if model.tab !== tab {
            model.tab = tab
            model.turn &+= 1
        }

        let panel = self.panel ?? make(in: window)
        panel.appearance = window.appearance
        guard let host = panel.contentView else { return }
        let size = host.fittingSize
        let pageOnRight = onScreen.midX < window.frame.midX
        // The title's line level with the row: the card's top that far above
        // the row's middle, in from the panel's margin.
        let top = onScreen.midY + padding + header / 2 + margin
        var origin = NSPoint(x: pageOnRight ? onScreen.maxX + gap - margin : onScreen.minX - gap - size.width + margin,
                             y: top - size.height)
        if let visible = window.screen?.visibleFrame {
            origin.y = max(visible.minY + 4, min(origin.y, visible.maxY - size.height - 4))
            origin.x = max(visible.minX + 4, min(origin.x, visible.maxX - size.width - 4))
        }
        let frame = NSRect(origin: origin, size: size)
        if moving, !Motion.reduced {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.16
                context.timingFunction = curve
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: true)
        }
        guard !moving else { return }
        panel.alphaValue = 0
        window.addChildWindow(panel, ordered: .above)
        self.panel = panel
        if Motion.reduced {
            panel.alphaValue = 1
        } else {
            NSAnimationContext.runAnimationGroup { context in
                context.duration = fade
                context.timingFunction = curve
                panel.animator().alphaValue = 1
            }
        }
        watch()
    }

    private static func make(in window: NSWindow) -> NSPanel {
        let host = Host(rootView: AnyView(CardView(model: model)))
        host.sizingOptions = [.intrinsicContentSize]
        let panel = NSPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.contentView = host
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.isReleasedWhenClosed = false
        return panel
    }

    private static func watch() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .scrollWheel]) { event in
            MainActor.assumeIsolated {
                if event.window !== panel { hide() }
            }
            return event
        }
        resign = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil,
                                                        queue: .main) { _ in MainActor.assumeIsolated { hide() } }
    }

    static func hide() {
        waiting?.cancel()
        waiting = nil
        leaving?.cancel()
        leaving = nil
        overCard = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if let resign { NotificationCenter.default.removeObserver(resign) }
        resign = nil
        guard let panel else { return }
        self.panel = nil
        shownTab = nil
        shownBrowser = nil
        panel.parent?.removeChildWindow(panel)
        if Motion.reduced {
            panel.orderOut(nil)
        } else {
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = fade
                context.timingFunction = curve
                panel.animator().alphaValue = 0
            }, completionHandler: {
                MainActor.assumeIsolated {
                    panel.orderOut(nil)
                    panel.alphaValue = 1
                }
            })
        }
    }

    /// A click on the card's buttons goes through at once, though the
    /// panel never becomes key.
    private final class Host: NSHostingView<AnyView> {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    }

    // MARK: - the row's side

    /// On a sidebar row: says where it is, for the card to stand beside it.
    /// The row hands its hover over itself (SideRow.hover).
    struct Row: ViewModifier {
        let tab: Tab
        let on: Bool

        func body(content: Content) -> some View {
            content
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame in
                    if on { TabHoverCard.rows[tab.id] = frame }
                }
                .onDisappear {
                    guard on else { return }
                    TabHoverCard.rows[tab.id] = nil
                    if shownTab === tab { TabHoverCard.hide() }
                }
        }
    }

    /// Up at once for a tab, for the bench: shown or why not, and its size.
    static func benchShow(_ tab: Tab, in browser: Browser, answer: @escaping ([String: Any]) -> Void) {
        guard let row = rows[tab.id] else { return answer(["error": "no row for that tab"]) }
        if let why = refusal(tab, in: browser) { return answer(["error": why]) }
        show(tab, in: browser, row: row)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            MainActor.assumeIsolated {
                guard let panel else { return answer(["error": "not shown"]) }
                answer(["shown": true, "width": panel.frame.width, "height": panel.frame.height,
                        "tab": model.tab?.id.uuidString ?? ""])
            }
        }
    }

    // MARK: - the card

    private struct CardView: View {
        @ObservedObject var model: Model

        var body: some View {
            Group {
                if let tab = model.tab, let browser = model.browser {
                    Card(tab: tab, browser: browser, bookmarks: browser.bookmarks, prefs: browser.prefs)
                        .id(model.turn)
                } else {
                    Color.clear.frame(width: TabHoverCard.width, height: 1)
                }
            }
            .padding(TabHoverCard.margin)
            .onHover { TabHoverCard.pointerOnCard($0) }
        }
    }

    private struct Card: View {
        @ObservedObject var tab: Tab
        let browser: Browser
        let bookmarks: Bookmarks
        @ObservedObject var prefs: Preferences
        @Environment(\.colorScheme) private var scheme

        private static let corner: CGFloat = 12
        private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Self.corner, style: .continuous) }
        private var dark: Bool { scheme == .dark }
        private var pinned: Bool { tab.pin != nil }
        private var kept: Bookmark? { tab.address.flatMap { bookmarks.bookmark(for: $0) } }
        /// Ardia leaves Split off the tab you're on and off a pin.
        private var splits: Bool { prefs.splitView && !pinned && !tab.bench && browser.active !== tab }
        private var host: String? {
            guard let url = tab.address else { return nil }
            if let host = url.host(percentEncoded: false), !host.isEmpty {
                return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
            }
            return url.scheme == "file" ? url.lastPathComponent : url.absoluteString
        }

        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 7) {
                    Mark(icon: prefs.glyph == .icons ? tab.icon : nil, letter: tab.monogram, size: 16)
                    Text(tab.label)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .modifier(ArdiaLook.FadingTitle())
                }
                .frame(height: TabHoverCard.header)
                if let host {
                    Text(host)
                        .font(.system(size: 11))
                        .foregroundStyle(Palette.ink.opacity(0.6))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.top, 4)
                }
                buttons.padding(.top, 8)
            }
            .padding(TabHoverCard.padding)
            .frame(width: TabHoverCard.width, alignment: .leading)
            .realGlass(in: shape, tint: DarkGlass.tint(with: ToastTint.colour(for: browser), dark: dark).opacity(0.65),
                       otherwise: dark ? Color(white: 0.16) : Color(white: 0.97))
            .shadow(color: .black.opacity(dark ? 0.5 : 0.18), radius: 10, y: 6)
        }

        @ViewBuilder
        private var buttons: some View {
            if #available(macOS 26, *) {
                GlassEffectContainer(spacing: 4) { actions }
            } else {
                actions
            }
        }

        private var actions: some View {
            HStack(spacing: 4) {
                CardButton(symbol: pinned ? "pin.slash" : "pin", title: pinned ? "Unpin" : "Pin") {
                    if pinned { browser.unpin(tab) } else { browser.pin(tab) }
                }
                .disabled(tab.bench)
                if tab.address != nil {
                    CardButton(symbol: kept == nil ? "bookmark" : "bookmark.fill", title: "Bookmark",
                               lit: kept != nil) {
                        if let kept { bookmarks.remove(kept.id) } else { browser.bookmark(tab) }
                    }
                }
                if splits {
                    CardButton(symbol: "rectangle.split.2x1", title: "Split") { browser.openInSplit(tab) }
                }
            }
        }
    }

    private struct CardButton: View {
        let symbol: String
        let title: String
        var lit = false
        let act: () -> Void
        @Environment(\.isEnabled) private var enabled
        @Environment(\.colorScheme) private var scheme
        @State private var over = false
        @State private var down = false

        private var dark: Bool { scheme == .dark }
        /// Ardia's pinned-tile inks: at rest, under the pointer, pressed.
        private var fill: Color {
            if down { return dark ? .white.opacity(0.31) : .white.opacity(0.70) }
            if over { return dark ? .white.opacity(0.16) : .white.opacity(0.55) }
            return dark ? .white.opacity(0.10) : .black.opacity(0.06)
        }
        private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

        var body: some View {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(lit ? Color.accentColor : Palette.ink.opacity(0.84))
                    .frame(width: 18, height: 16)
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.ink.opacity(0.84))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .opacity(enabled ? 1 : 0.4)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .realGlass(in: shape, tint: lit ? Color.accentColor.opacity(0.2) : nil,
                       interactive: enabled, otherwise: fill)
            .scaleEffect(down && !Motion.reduced ? Motion.give : 1)
            .animation(down ? ArdiaMotion.pressIn : ArdiaMotion.release, value: down)
            .contentShape(shape)
            .onHover { over = $0 && enabled }
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { _ in if enabled, !down { down = true } }
                .onEnded { value in
                    down = false
                    guard enabled, abs(value.translation.width) < 30, abs(value.translation.height) < 30 else { return }
                    TabHoverCard.hide()
                    act()
                })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if enabled { TabHoverCard.hide(); act() } }
        }
    }
}
