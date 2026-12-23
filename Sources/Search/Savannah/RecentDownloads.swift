import AppKit
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

// The downloads button at the sidebar's foot, by the page's corner, and the
// card it opens (Settings › Downloads › Open Downloads, as savannah starts):
// what is coming in, with how far it is, and the newest files, each a click
// from opening, a drag from anywhere else, and its magnifier from the
// Finder. View all downloads goes to Search's own page, as ⇧⌘J does.
//
// Search's floating card (DownloadsFloat) is a window of its own, where
// Liquid Glass is drawn inactive, flat; this one stands in the browser's
// window, as the tab hover card does, and points at its button.
@MainActor
enum RecentDownloads {
    nonisolated static let width: CGFloat = 312
    nonisolated static let corner: CGFloat = 20
    /// The point toward the button: how far it reaches and half its foot.
    nonisolated static let point: CGFloat = 9
    nonisolated static let pointHalf: CGFloat = 15
    /// From the button to the tip, and from the window's sides to the card.
    nonisolated static let gap: CGFloat = 1
    nonisolated static let side: CGFloat = 8
    /// Finished files shown, at most; fewer the more is still coming in.
    nonisolated static let most = 4

    final class Model: ObservableObject {
        @Published fileprivate(set) var owner: ObjectIdentifier?
        /// The button, in the window from its top left.
        @Published fileprivate(set) var button = CGRect.zero
        fileprivate weak var browser: Browser?
        fileprivate weak var anchor: NSView?
        fileprivate(set) var frame = CGRect.zero
    }

    private static let model = Model()
    private static var monitor: Any?
    private static var watches: [Any] = []

    static func isUp(in browser: Browser) -> Bool { model.owner == ObjectIdentifier(browser) }
    /// Where the card is drawn, for the bench.
    static var frame: CGRect { model.frame }
    static var button: CGRect { model.button }

    /// Whether the button stands at the foot's corner by the page, apart
    /// from the doors in the middle.
    static func atCorner(_ prefs: Preferences) -> Bool { prefs.downloadsOpening == .recent }

    // MARK: - in and out

    /// Asked for or put away by the button (FetchDoor.float).
    static func float(_ on: Bool, for browser: Browser, from view: NSView?, live: Bool) {
        guard on else { return hide(for: browser) }
        guard live, let view, view.window != nil, view.window === browser.window || browser.window == nil else { return }
        show(browser, from: view)
    }

    private static func show(_ browser: Browser, from view: NSView) {
        if let shown = model.browser, shown !== browser { shown.downloadsHanging = false }
        model.anchor = view
        measure()
        guard !isUp(in: browser) else { return }
        TabHoverCard.hide()
        model.browser = browser
        withAnimation(Motion.reduced ? nil : PopIn.spring) { model.owner = ObjectIdentifier(browser) }
        watch()
    }

    static func hide(for browser: Browser) {
        guard isUp(in: browser) else { return }
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        watches.forEach(NotificationCenter.default.removeObserver)
        watches = []
        model.browser = nil
        model.anchor = nil
        model.frame = .zero
        withAnimation(Motion.quick) { model.owner = nil }
    }

    private static func measure() {
        guard let anchor = model.anchor, let content = anchor.window?.contentView else { return }
        let now = place(anchor.convert(anchor.bounds, to: nil), in: content)
        if now != model.button { model.button = now }
    }

    /// A box in the window's own points, from its top left.
    private static func place(_ box: NSRect, in content: NSView) -> CGRect {
        let inside = content.convert(box, from: nil)
        guard !content.isFlipped else { return inside }
        return CGRect(x: inside.minX, y: content.bounds.height - inside.maxY, width: inside.width, height: inside.height)
    }

    /// Away with a click anywhere but the card and its button, which closes
    /// it itself; with Escape; and with savannah going to the back.
    private static func watch() {
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .otherMouseDown, .keyDown]) { event in
            MainActor.assumeIsolated {
                guard let browser = model.browser else { return event }
                if event.type == .keyDown {
                    guard event.keyCode == 53 else { return event }
                    browser.downloadsHanging = false
                    return nil
                }
                if let window = model.anchor?.window, event.window === window, let content = window.contentView {
                    let at = place(NSRect(origin: event.locationInWindow, size: .zero), in: content).origin
                    if model.frame.contains(at) || model.button.contains(at) { return event }
                }
                browser.downloadsHanging = false
                return event
            }
        }
        let center = NotificationCenter.default
        watches = [
            center.addObserver(forName: NSWindow.didResizeNotification, object: model.anchor?.window, queue: .main) { _ in
                // Once the column has been laid out in the new size.
                DispatchQueue.main.async { measure() }
            },
            center.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { model.browser?.downloadsHanging = false }
            },
        ]
    }

    // MARK: - where it stands

    struct Spot: Equatable {
        var origin: CGPoint
        /// The point's tip, from the card's left.
        var tip: CGFloat
        /// Over the button, pointing down; or under one high in the window.
        var above: Bool
    }

    /// Over the button, or under it in the window's top half, its middle
    /// with the button's as far as the window's sides let it.
    nonisolated static func spot(button: CGRect, room: CGSize, height: CGFloat) -> Spot {
        let above = button.midY > room.height / 2
        let x = max(side, min(button.midX - width / 2, room.width - width - side))
        let y = above ? max(side, button.minY - gap - height) : max(side, min(button.maxY + gap, room.height - height - side))
        let reach = corner + pointHalf
        return Spot(origin: CGPoint(x: x, y: y), tip: max(reach, min(button.midX - x, width - reach)), above: above)
    }

    /// How many finished files are listed beside `coming` still on their way.
    nonisolated static func listed(coming: Int) -> Int { max(1, most - coming) }

    // MARK: - what a row says

    /// A finished file's line: its size, when it came and from where.
    nonisolated static func said(size: Int64?, when: String, from: String) -> String {
        [size.map { ByteCountFormatter.string(fromByteCount: $0, countStyle: .file) }, when, from]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    /// Not "in 0s", nor counting its first seconds.
    static func when(_ date: Date, now: Date = Date()) -> String {
        now.timeIntervalSince(date) < 60 ? "just now" : When.said(date)
    }

    /// One on its way: how far, and of how much.
    nonisolated static func progress(fraction: Double?, done: Int64, of total: Int64) -> String {
        let came = ByteCountFormatter.string(fromByteCount: done, countStyle: .file)
        guard total > 0, let fraction else { return came }
        return "\(Int((fraction * 100).rounded(.down)))% · \(came) of \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file))"
    }

    /// The file's size on disk; none for a folder, an app among them.
    nonisolated static func size(of url: URL) -> Int64? {
        guard let facts = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]), facts.isRegularFile == true
        else { return nil }
        return facts.fileSize.map(Int64.init)
    }

    // MARK: - the card in the window

    struct Layer: View {
        let browser: Browser
        @ObservedObject private var state = RecentDownloads.model
        @State private var height: CGFloat = 220
        @Environment(\.tabGlowBehind) private var behind
        @Environment(\.colorScheme) private var scheme

        var body: some View {
            // Nothing over the page while it is away (see TabHoverCard.Layer).
            if state.owner == ObjectIdentifier(browser) { layer }
        }

        private var layer: some View {
            GeometryReader { proxy in
                let bounds = proxy.frame(in: .global)
                let spot = RecentDownloads.spot(button: state.button.offsetBy(dx: -bounds.minX, dy: -bounds.minY),
                                                room: bounds.size, height: height)
                Card(browser: browser, loot: browser.loot, fetches: browser.fetches, prefs: browser.prefs,
                     tip: spot.tip, above: spot.above)
                    // In the sidebar's ink, as the tab hover card is.
                    .environment(\.colorScheme, TabGlow.on(browser.prefs) ? (TabGlow.lit(behind).sidebarDark ? .dark : .light) : scheme)
                    .fixedSize()
                    .contentShape(Rectangle())
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { frame in
                        guard state.owner == ObjectIdentifier(browser) else { return }
                        height = frame.height
                        state.frame = frame
                    }
                    .modifier(Grown(from: UnitPoint(x: spot.tip / RecentDownloads.width, y: spot.above ? 1 : 0)))
                    .offset(x: spot.origin.x, y: spot.origin.y)
            }
            .transition(.opacity)
        }
    }

    /// Out of the button: grown from the tip of its point.
    private struct Grown: ViewModifier {
        let from: UnitPoint
        @State private var out = false

        func body(content: Content) -> some View {
            content
                .scaleEffect(out || Motion.reduced ? 1 : 0.86, anchor: from)
                .animation(Motion.reduced ? nil : PopIn.spring, value: out)
                .onAppear { out = true }
        }
    }

    /// The card's outline: round corners, and a soft point toward the button.
    struct Outline: Shape {
        var tip: CGFloat
        var above: Bool

        func path(in rect: CGRect) -> Path {
            let point = RecentDownloads.point, half = RecentDownloads.pointHalf
            let body = CGRect(x: rect.minX, y: rect.minY + (above ? 0 : point), width: rect.width, height: rect.height - point)
            let foot = above ? body.maxY : body.minY
            let end = above ? rect.maxY : rect.minY
            let into: CGFloat = above ? -1 : 1
            let x = rect.minX + tip
            var nib = Path()
            nib.move(to: CGPoint(x: x - half, y: foot + into))
            nib.addLine(to: CGPoint(x: x - half, y: foot))
            nib.addCurve(to: CGPoint(x: x, y: end), control1: CGPoint(x: x - half * 0.45, y: foot), control2: CGPoint(x: x - half * 0.36, y: end))
            nib.addCurve(to: CGPoint(x: x + half, y: foot), control1: CGPoint(x: x + half * 0.36, y: end), control2: CGPoint(x: x + half * 0.45, y: foot))
            nib.addLine(to: CGPoint(x: x + half, y: foot + into))
            nib.closeSubpath()
            return Path(roundedRect: body, cornerRadius: RecentDownloads.corner, style: .continuous).union(nib)
        }
    }

    /// The popups' Liquid Glass, thicker, so the words read over any page.
    private struct Ground: ViewModifier {
        let shape: Outline
        @Environment(\.colorScheme) private var scheme
        @Environment(\.popupTint) private var tint
        @Environment(\.popupAmount) private var amount
        @Environment(\.popupLiquid) private var liquid
        @Environment(\.accessibilityReduceTransparency) private var solid

        func body(content: Content) -> some View {
            if #available(macOS 26, *), liquid, !solid {
                let dark = scheme == .dark
                let smoke = PaneGlass<Outline>.liquidTint(tint, amount: amount, dark: dark)
                content
                    .glassEffect(Glass.regular.tint(smoke.opacity(dark ? 1 : 0.9)), in: shape)
                    .shadow(color: .black.opacity(dark ? 0.32 : 0.14), radius: 22, y: 8)
            } else {
                content.paneGlass(in: shape)
            }
        }
    }

    // MARK: - the card

    private struct Card: View {
        let browser: Browser
        @ObservedObject var loot: Loot
        @ObservedObject var fetches: Fetches
        @ObservedObject var prefs: Preferences
        let tip: CGFloat
        let above: Bool

        private var coming: [FetchEntry] { fetches.entries.filter { $0.profile == browser.profileID } }

        var body: some View {
            // The newest first, and no more of them than leave room.
            let coming = Array(self.coming.suffix(RecentDownloads.most).reversed())
            let kept = Array(loot.kept.prefix(RecentDownloads.listed(coming: coming.count)))
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    SerifHeading(text: "Recent downloads", size: 21, tracking: 0.014)
                    Spacer(minLength: 0)
                    Knob(symbol: "folder", help: "Open the Downloads Folder") {
                        close()
                        NSWorkspace.shared.open(browser.downloadsFolder)
                    }
                }
                .padding(.leading, 9)
                .padding(.trailing, 5)
                .padding(.bottom, 5)

                if coming.isEmpty, kept.isEmpty {
                    nothing
                } else {
                    ForEach(coming) { entry in
                        Coming(entry: entry, browser: browser).transition(.opacity)
                    }
                    ForEach(kept) { keep in
                        Kept(keep: keep, open: { close(); loot.open(keep) }, reveal: { close(); loot.reveal(keep) })
                            .transition(.opacity)
                    }
                }

                Rectangle().fill(Palette.ink.opacity(0.12)).frame(height: 1)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                All { close(); browser.showDownloads() }
            }
            .animation(Motion.quick, value: coming.map(\.id))
            .animation(Motion.quick, value: kept.map(\.id))
            .padding(.horizontal, 7)
            .padding(.top, 9)
            .padding(.bottom, 7)
            .frame(width: RecentDownloads.width, alignment: .leading)
            .padding(above ? .bottom : .top, RecentDownloads.point)
            .modifier(Ground(shape: Outline(tip: tip, above: above)))
            .environment(\.popupLiquid, prefs.glass && GlassStyle.liquidAvailable)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Recent downloads")
        }

        private func close() { browser.downloadsHanging = false }

        private var nothing: some View {
            VStack(alignment: .leading, spacing: 3) {
                Text("Nothing here yet")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Palette.ink)
                Text("Files you download land in \(browser.downloadsFolder.lastPathComponent).")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Palette.ink.opacity(0.72))
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
        }
    }

    /// A row's place: its picture, two lines, and what can be done with it.
    private struct Row<Picture: View, Lines: View, Knobs: View>: View {
        var hovering: Bool
        @ViewBuilder let picture: () -> Picture
        @ViewBuilder let lines: () -> Lines
        @ViewBuilder let knobs: () -> Knobs

        var body: some View {
            HStack(spacing: 10) {
                picture().frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 3) { lines() }
                    .frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 0) { knobs() }
            }
            .padding(.leading, 9)
            .padding(.trailing, 5)
            .padding(.vertical, 7)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Palette.ink.opacity(hovering ? 0.1 : 0)))
            .contentShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .animation(Motion.quick, value: hovering)
        }
    }

    private struct Name: View {
        let text: String
        var gone = false

        var body: some View {
            Text(text)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Palette.ink.opacity(gone ? 0.5 : 1))
                .lineLimit(1)
                .truncationMode(.middle)
        }
    }

    private struct Facts: View {
        let text: String

        var body: some View {
            Text(text)
                .font(.system(size: 11.5))
                .monospacedDigit()
                .foregroundStyle(Palette.ink.opacity(0.72))
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }

    /// A finished file: a click opens it, its magnifier shows it in the
    /// Finder, and it drags out as itself.
    private struct Kept: View {
        let keep: Keep
        let open: () -> Void
        let reveal: () -> Void
        @State private var hovering = false

        var body: some View {
            let there = keep.stillThere
            let row = Row(hovering: hovering && there) {
                Picture(url: keep.url, there: there)
            } lines: {
                Name(text: keep.name, gone: !there)
                Facts(text: there ? RecentDownloads.said(size: RecentDownloads.size(of: keep.url), when: RecentDownloads.when(keep.date), from: keep.from)
                    : "Moved or deleted")
            } knobs: {
                if there { Knob(symbol: "magnifyingglass", help: "Show in Finder", act: reveal) }
            }
            .onHover { hovering = $0 }
            .onTapGesture { if there { open() } }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { if there { open() } }
            .accessibilityAction(named: "Show in Finder") { if there { reveal() } }
            if there {
                row.onDrag { keep.dragged ?? NSItemProvider() } preview: {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: keep.path)).resizable().frame(width: 32, height: 32)
                }
            } else {
                row
            }
        }
    }

    /// One still on its way, or stopped on it.
    private struct Coming: View {
        @ObservedObject var entry: FetchEntry
        let browser: Browser
        @State private var hovering = false

        private var line: String {
            let far = RecentDownloads.progress(fraction: entry.fraction, done: entry.completedBytes, of: entry.totalBytes)
            switch entry.state {
            case .downloading: return entry.stalled ? "Stalled · \(far)" : far
            case .pausing: return entry.stopping
            case .paused: return "Paused · \(far)"
            case .resuming: return "Resuming…"
            case .failed: return entry.errorDescription ?? "The download failed."
            }
        }

        private var failed: Bool { entry.state == .failed }

        var body: some View {
            Row(hovering: hovering || entry.spotlit) {
                Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: (entry.name as NSString).pathExtension) ?? .data))
                    .resizable()
                    .opacity(failed ? 0.5 : 1)
            } lines: {
                Name(text: entry.name)
                if !failed {
                    Bar(fraction: entry.fraction, still: entry.state != .downloading)
                }
                Facts(text: line)
            } knobs: {
                if entry.canPause {
                    Knob(symbol: "pause.fill", help: "Pause") { browser.pauseDownload(entry) }
                } else if entry.canResume {
                    Knob(symbol: "play.fill", help: "Resume") { browser.resumeDownload(entry) }
                } else if entry.canRetry {
                    Knob(symbol: "arrow.clockwise", help: "Retry") { browser.retryDownload(entry) }
                }
                Knob(symbol: "xmark", help: failed || entry.state == .paused ? "Remove" : "Cancel") { browser.cancelDownload(entry) }
            }
            .onHover { hovering = $0 }
            .help(failed ? line : "")
        }
    }

    /// How far a file has come; no size given, an empty line.
    private struct Bar: View {
        let fraction: Double?
        let still: Bool

        var body: some View {
            GeometryReader { room in
                RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Palette.ink.opacity(0.16))
                RoundedRectangle(cornerRadius: 2, style: .continuous).fill(Palette.ink.opacity(still ? 0.45 : 0.9))
                    .frame(width: room.size.width * min(1, max(0, fraction ?? 0)))
                    .animation(Motion.timed(.easeOut(duration: 0.2)), value: fraction)
            }
            .frame(height: 4)
            .accessibilityHidden(true)
        }
    }

    /// The file itself where it has a face (a picture, a film, a PDF), else
    /// its icon as the Finder draws it.
    private struct Picture: View {
        let url: URL
        let there: Bool
        @State private var face: NSImage?
        @Environment(\.displayScale) private var scale

        var body: some View {
            Group {
                if let face {
                    Image(nsImage: face).resizable().scaledToFill()
                        .frame(width: 34, height: 34)
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Palette.ink.opacity(0.14), lineWidth: 0.5))
                } else {
                    Image(nsImage: there ? NSWorkspace.shared.icon(forFile: url.path)
                        : NSWorkspace.shared.icon(for: UTType(filenameExtension: url.pathExtension) ?? .data))
                        .resizable()
                        .opacity(there ? 1 : 0.4)
                }
            }
            .accessibilityHidden(true)
            .task(id: url) {
                face = nil
                guard there, let type = UTType(filenameExtension: url.pathExtension),
                      type.conforms(to: .image) || type.conforms(to: .movie) || type.conforms(to: .pdf) else { return }
                let asked = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 68, height: 68), scale: scale,
                                                         representationTypes: .thumbnail)
                face = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: asked).nsImage
            }
        }
    }

    /// A small button of the card's.
    private struct Knob: View {
        let symbol: String
        let help: String
        let act: () -> Void
        @State private var hovering = false

        var body: some View {
            Button(action: act) {
                Image(systemName: symbol)
                    .font(.system(size: symbol.hasSuffix("fill") ? 11 : 12.5, weight: .medium))
                    .foregroundStyle(Palette.ink.opacity(hovering ? 1 : 0.72))
                    .frame(width: 28, height: 28)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Palette.ink.opacity(hovering ? 0.12 : 0)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .help(help)
            .accessibilityLabel(help)
            .animation(Motion.quick, value: hovering)
        }
    }

    /// The card's foot, to all of them.
    private struct All: View {
        let act: () -> Void
        @State private var hovering = false

        var body: some View {
            Button(action: act) {
                HStack {
                    Text("View all downloads").font(.system(size: 13))
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                        .offset(x: hovering && !Motion.reduced ? 2 : 0)
                        .padding(.trailing, 5)
                }
                .foregroundStyle(Palette.ink.opacity(hovering ? 1 : 0.8))
                .padding(.horizontal, 9)
                .frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Palette.ink.opacity(hovering ? 0.1 : 0)))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            .animation(Motion.quick, value: hovering)
        }
    }

    // MARK: - the button

    /// An arrow in a circle, the circle filling round as files come in, and
    /// a check for the arrow once they are.
    struct Glyph: View {
        @ObservedObject var gauge: FetchGauge
        let rest: Color
        let check: Bool
        private static let size: CGFloat = 14

        private var running: Bool { gauge.showing && !gauge.done }

        var body: some View {
            ZStack {
                if running, gauge.fraction == nil {
                    Ring(size: Self.size)
                } else {
                    Circle().stroke(running ? Palette.ink.opacity(0.24) : (gauge.done ? Palette.ink : rest), lineWidth: 1.4)
                    if running, let fraction = gauge.fraction {
                        Circle()
                            .trim(from: 0, to: max(0.02, fraction))
                            .stroke(Palette.ink, style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(Motion.timed(.easeOut(duration: 0.2)), value: fraction)
                    }
                }
                Image(systemName: gauge.done && check ? "checkmark" : "arrow.down")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(gauge.showing ? Palette.ink : rest)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: Self.size, height: Self.size)
        }
    }

    /// As wide as the button at the other end of the foot, where the row has
    /// it to spare, so the spaces' buttons stay in the column's middle.
    struct Balance: View {
        let on: Bool
        var body: some View { if on { Color.clear.frame(width: 26, height: 26) } }
    }
}
