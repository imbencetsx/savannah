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
    /// From the row's edge to the card's.
    static let gap: CGFloat = 10
    static let width: CGFloat = 264
    static let padding: CGFloat = 10
    static let header: CGFloat = 18

    private static var waiting: DispatchWorkItem?
    private static var leaving: DispatchWorkItem?
    private static var overCard = false
    private static var monitor: Any?
    private static var resign: Any?
    private static let model = Model()

    static var isShown: Bool { model.tab != nil }

    /// Whether the rows hand their hover here rather than to Search's glance.
    static func on(_ prefs: Preferences) -> Bool { wanted && prefs.sidebar && !prefs.sideIcons }

    final class Model: ObservableObject {
        weak var browser: Browser?
        @Published var tab: Tab?
        @Published var row = CGRect.zero
        @Published var generation = 0
        var frame = CGRect.zero
    }

    // MARK: - hover

    /// Where each row is in its window (SwiftUI's global space), as the rows
    /// say it (Row).
    private static var rows: [Tab.ID: Placed] = [:]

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
        let delay = isShown ? nextDelay : firstDelay
        let work = DispatchWorkItem { [weak tab, weak browser] in
            MainActor.assumeIsolated {
                guard let tab, let browser, let row = rows[tab.id]?.frame else { return }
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
        guard refusal(tab, in: browser) == nil else { return }
        if model.browser !== browser { hide() }
        model.browser = browser
        model.row = row
        model.generation &+= 1
        model.tab = tab
        if monitor == nil { watch() }
    }

    private static func watch() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown, .scrollWheel]) { event in
            MainActor.assumeIsolated {
                guard event.type != .keyDown, event.type != .scrollWheel,
                      let window = model.browser?.window, event.window === window,
                      let content = window.contentView else { hide(); return }
                var point = content.convert(event.locationInWindow, from: nil)
                if !content.isFlipped { point.y = content.bounds.height - point.y }
                if !model.frame.contains(point) { hide() }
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
        guard isShown else { return }
        model.browser = nil
        model.tab = nil
        model.frame = .zero
    }

    // MARK: - the row's side

    /// On a sidebar row: says where it is, for the card to stand beside it.
    /// The row hands its hover over itself (SideRow.hover).
    ///
    /// Each row says its tab's place under a mark of its own, and takes back
    /// only what it said: rows made anew (a space's colour changed, the
    /// column drawn again) said where they were before the old ones went,
    /// and the old ones, going, took the new ones' places with them; and as
    /// a tab opens, each row takes the next one's tab.
    struct Row: ViewModifier {
        let tab: Tab
        let on: Bool
        /// Where the row is, kept for a tab that comes into it.
        @State private var frame: CGRect?
        @State private var mark = UUID()

        func body(content: Content) -> some View {
            content
                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame in
                    self.frame = frame
                    if on { TabHoverCard.rows[tab.id] = Placed(by: mark, frame: frame) }
                }
                // Another space's tab come into this row (Browser.rowKey),
                // where it stands still: no change of place said where it
                // was, and after a switch of spaces no card came up.
                .onChange(of: tab.id) { was, now in
                    guard on else { return }
                    if TabHoverCard.rows[was]?.by == mark { TabHoverCard.rows[was] = nil }
                    if model.tab?.id == was { TabHoverCard.hide() }
                    if let frame { TabHoverCard.rows[now] = Placed(by: mark, frame: frame) }
                }
                .onDisappear {
                    guard on, TabHoverCard.rows[tab.id]?.by == mark else { return }
                    TabHoverCard.rows[tab.id] = nil
                    if model.tab === tab { TabHoverCard.hide() }
                }
        }
    }

    /// A row's place, and which row said it.
    struct Placed {
        let by: UUID
        let frame: CGRect
    }

    /// Up at once for a tab, for the bench: shown or why not, and its size.
    static func benchShow(_ tab: Tab, in browser: Browser, answer: @escaping ([String: Any]) -> Void) {
        guard let row = rows[tab.id]?.frame else { return answer(["error": "no row for that tab"]) }
        if let why = refusal(tab, in: browser) { return answer(["error": why]) }
        show(tab, in: browser, row: row)
        browser.window?.layoutIfNeeded()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            MainActor.assumeIsolated {
                guard isShown, !model.frame.isEmpty else { return answer(["error": "not shown"]) }
                answer(["shown": true, "width": model.frame.width, "height": model.frame.height,
                        "x": model.frame.minX, "y": model.frame.minY,
                        "tab": model.tab?.id.uuidString ?? ""])
            }
        }
    }

    // MARK: - the card

    // A non-key NSPanel draws inactive Liquid Glass without its colour or
    // reflections. Keep the card above the page in the key window instead.
    struct Layer: View {
        let browser: Browser
        @ObservedObject private var state = TabHoverCard.model
        @State private var height: CGFloat = 108
        @Environment(\.tabGlowBehind) private var behind
        @Environment(\.colorScheme) private var scheme

        var body: some View {
            // Nothing over the page while no card is up: a layer the
            // window's size, empty, still stood over the page and took its
            // hover away.
            if state.browser === browser, state.tab != nil { layer }
        }

        private var layer: some View {
            GeometryReader { proxy in
                if state.browser === browser, let tab = state.tab {
                    let bounds = proxy.frame(in: .global)
                    let origin = TabHoverCard.origin(row: state.row, bounds: bounds, height: height)
                    Card(tab: tab, browser: browser, bookmarks: browser.bookmarks, prefs: browser.prefs)
                        // With the glowing highlight, in the sidebar's ink,
                        // as the row it comes from: not white beside its
                        // black title.
                        .environment(\.colorScheme, TabGlow.on(browser.prefs) ? (TabGlow.lit(behind).sidebarDark ? .dark : .light) : scheme)
                        .id("\(tab.id)-\(state.generation)")
                        .fixedSize()
                        .contentShape(Rectangle())
                        .onHover { TabHoverCard.pointerOnCard($0) }
                        .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame in
                            guard state.browser === browser, state.tab === tab else { return }
                            height = frame.height
                            state.frame = frame
                        }
                        .offset(x: origin.x, y: origin.y)
                        .animation(Motion.reduced ? nil : .easeInOut(duration: 0.16), value: origin)
                        .transition(.opacity)
                }
            }
            .animation(Motion.reduced ? nil : .easeOut(duration: fade), value: state.tab != nil)
        }
    }

    /// Keep the title level with the row, except at the bottom of the window.
    static func origin(row: CGRect, bounds: CGRect, height: CGFloat) -> CGPoint {
        let x = row.midX < bounds.midX ? row.maxX + gap : row.minX - gap - width
        let y = row.midY - padding - header / 2
        return CGPoint(x: max(4, min(x - bounds.minX, bounds.width - width - 4)),
                       y: max(4, min(y - bounds.minY, bounds.height - height - 4)))
    }

    private struct Card: View {
        @ObservedObject var tab: Tab
        let browser: Browser
        let bookmarks: Bookmarks
        @ObservedObject var prefs: Preferences
        @Environment(\.hoverAccent) private var accent
        private static let corner: CGFloat = 18
        private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Self.corner, style: .continuous) }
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
                        .foregroundStyle(Palette.ink.opacity(0.75))
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .padding(.top, 4)
                }
                buttons.padding(.top, 8)
            }
            .padding(TabHoverCard.padding)
            .frame(width: TabHoverCard.width, alignment: .leading)
            .modifier(Ground(shape: shape))
            .environment(\.popupTint, accent)
            // The Mac's own Liquid Glass, card and buttons, whatever the
            // window's glass and the tab highlight are; with the window's
            // glass off, the plain pane.
            .environment(\.popupLiquid, prefs.glass && GlassStyle.liquidAvailable)
        }

        @ViewBuilder
        private var buttons: some View {
            if #available(macOS 26, *) {
                GlassEffectContainer(spacing: 0) { actions }
            } else {
                actions
            }
        }

        private var actions: some View {
            HStack(spacing: 6) {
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

    /// The card's glass: clearer than the other popups', so the page shows
    /// through it (thick enough in the dark to read over a white one), and its buttons stand off it as glass of their own.
    private struct Ground: ViewModifier {
        let shape: RoundedRectangle
        @Environment(\.colorScheme) private var scheme
        @Environment(\.popupTint) private var tint
        @Environment(\.popupAmount) private var amount
        @Environment(\.popupLiquid) private var liquid
        @Environment(\.accessibilityReduceTransparency) private var solid

        func body(content: Content) -> some View {
            if #available(macOS 26, *), liquid, !solid {
                let dark = scheme == .dark
                let smoke = PaneGlass<RoundedRectangle>.liquidTint(tint, amount: min(1, amount * 2), dark: dark)
                content
                    .glassEffect(Glass.regular.tint(smoke.opacity(dark ? 0.85 : 0.5)), in: shape)
                    .shadow(color: .black.opacity(dark ? 0.28 : 0.1), radius: 22, y: 8)
            } else {
                content.paneGlass(in: shape, tintEmphasis: 2)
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
        @Environment(\.popupTint) private var tint
        @Environment(\.popupAmount) private var amount
        @Environment(\.popupLiquid) private var liquid
        @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
        @State private var over = false
        @State private var down = false

        private var dark: Bool { scheme == .dark }
        /// Ardia's pinned-tile inks: at rest, under the pointer, pressed.
        private var fill: Color {
            if down { return dark ? .white.opacity(0.2) : .black.opacity(0.12) }
            if over { return dark ? .white.opacity(0.12) : .black.opacity(0.08) }
            return dark ? .white.opacity(0.06) : .black.opacity(0.04)
        }
        /// A quiet accent at rest, stronger under the pointer or when selected.
        private var buttonTint: Color? {
            let strength = 0.6 + 0.4 * min(max(amount, 0), 1)
            return tint?.opacity(strength * (lit || over ? 0.32 : (dark ? 0.16 : 0.23)))
        }
        private var glassTint: Color {
            let light = Color.white.opacity(dark ? (lit || over ? 0.2 : 0.1) : (lit || over ? 0.5 : 0.3))
            guard let tint else { return light }
            let mixed = NSColor(tint).usingColorSpace(.sRGB)?.blended(withFraction: dark ? 0.35 : 0.55, of: .white)
            return (mixed.map { Color(nsColor: $0) } ?? .white).opacity(lit || over ? 0.34 : 0.2)
        }
        private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 10, style: .continuous) }

        @ViewBuilder
        private func surface(_ label: some View) -> some View {
            if #available(macOS 26, *), liquid, !reduceTransparency {
                // A pane of its own on the card's: light in dark mode as
                // in light, so its rim and its shine show.
                let glass = Glass.regular.tint(glassTint)
                label.glassEffect(enabled ? glass.interactive() : glass, in: shape)
            } else {
                label.background {
                    shape.fill(fill)
                    if let buttonTint { shape.fill(buttonTint) }
                }
                .overlay {
                    shape.strokeBorder((dark ? Color.white : .black).opacity(over ? 0.1 : 0.05), lineWidth: 0.5)
                }
            }
        }

        var body: some View {
            surface(VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ink.opacity(lit ? 1 : 0.84))
                    .frame(width: 18, height: 16)
                Text(title)
                    .font(.system(size: 10))
                    .foregroundStyle(Palette.ink.opacity(0.84))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .opacity(enabled ? 1 : 0.4)
            .frame(maxWidth: .infinity)
            .frame(height: 44))
            .animation(Motion.quick, value: over)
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
