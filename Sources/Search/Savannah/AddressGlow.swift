import SwiftUI
import WebKit

// [savannah] While the page loads, a refresh as much as a link, the
// address bar's foot lights up from its left as far as the page has come,
// in the space's colours flowing along it, white and greys where it has none; once the page is in, the light
// runs to the end and lets go. Drawn over the bar and never in the way of
// a click; with Reduce Motion, the colours stand still.

struct AddressGlow: View {
    nonisolated static let key = "address.glow"
    static var wanted: Bool {
        get { Store.settings.bool(forKey: key) }
        set { Store.settings.set(newValue, forKey: key) }
    }

    @ObservedObject var nav: Navigation
    /// The tab whose page it follows: its view is read as a load starts.
    let tab: Tab
    /// The space's colours, or none: the window's own ink then.
    let colours: [Color]
    /// The bar's corners: the light keeps to the straight between them.
    let corner: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @StateObject private var progress = LoadProgress()
    @State private var on = false
    /// How far the light reaches, 0 to 1, as drawn.
    @State private var reach: Double = 0

    /// Once along the bar, in seconds.
    static let period = 1.4
    static let thickness: CGFloat = 1.5
    /// How soft the light's leading edge is, in points.
    static let edge: CGFloat = 36

    /// Room left about the line for its light to spread into, in points.
    static let spill: CGFloat = 10

    var body: some View {
        GeometryReader { box in
            let size = box.size
            // The straight run of the bar's foot, between its curves.
            let span = max(0, size.width - corner * 2)
            TimelineView(.animation(paused: !on || reduceMotion)) { time in
                let phase = reduceMotion ? 0 : time.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: Self.period) / Self.period
                // The light it throws, spilling past the bar, then the line
                // itself: the colours flowing along the bar's foot.
                ZStack(alignment: .bottom) {
                    line(height: Self.thickness * 4, span: span, phase: phase)
                        .blur(radius: 6)
                        .opacity(0.55)
                    line(height: Self.thickness, span: span, phase: phase)
                        .opacity(0.9)
                }
                .frame(width: span, alignment: .bottom)
                .padding(Self.spill)
                // As far as the page has come, from the left.
                .mask(alignment: .leading) {
                    LinearGradient(stops: [.init(color: .white, location: 0),
                                           .init(color: .white, location: max(0, 1 - Self.edge / max(Self.spill + span * reach, 1))),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: Self.spill + (span + Self.edge) * reach)
                }
                .offset(y: Self.spill)
                .frame(width: size.width, height: size.height, alignment: .bottom)
            }
        }
        .opacity(on ? 1 : 0)
        .animation(on ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.45), value: on)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: nav.loading, initial: true) { _, _ in progress.watch(tab) }
        .onChange(of: nav.chromiumProgress) { _, _ in progress.watch(tab) }
        .onChange(of: progress.fraction) { was, now in
            // A new load starts from the left at once, not run back to it.
            if now < was { reach = now } else { withAnimation(.linear(duration: 0.25)) { reach = now } }
        }
        .onChange(of: progress.loading, initial: true) { _, loading in
            if loading {
                on = true
            } else if on {
                // Run to the end first: a light that stops halfway reads as
                // a page that didn't come.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    if !progress.loading { on = false }
                }
            }
        }
    }

    /// The flowing colours along the bar's foot, that thick, fading out
    /// where the curves begin.
    private func line(height: CGFloat, span: CGFloat, phase: Double) -> some View {
        flow(width: span, phase: phase)
            .frame(width: span, height: height)
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0),
                                         .init(color: .white, location: 0.12),
                                         .init(color: .white, location: 0.88),
                                         .init(color: .clear, location: 1)],
                                 startPoint: .leading, endPoint: .trailing))
    }

    /// The colours running along: the gradient twice, side by side, slid
    /// by `phase` of its width, so it flows without a seam.
    private func flow(width: CGFloat, phase: Double) -> some View {
        let tones = Self.tones(colours, dark: scheme == .dark)
        let gradient = LinearGradient(colors: tones + [tones[0]], startPoint: .leading, endPoint: .trailing)
        return HStack(spacing: 0) {
            gradient.frame(width: width)
            gradient.frame(width: width)
        }
        .offset(x: -CGFloat(phase) * width)
        .frame(width: width, alignment: .leading)
        .clipped()
    }

    /// The colours to flow between: the space's accent, one colour even
    /// for a gradient (the middle of it), made vivid enough to read on the
    /// window, with a lighter and a deeper turn of itself so the line is
    /// seen to move. None, the window's own ink: white and greys in a dark
    /// window, a soft dark line in a light one, where white wouldn't show.
    static func tones(_ colours: [Color], dark: Bool) -> [Color] {
        if let accent = accent(colours, dark: dark) {
            return [accent.base, accent.light, accent.base, accent.deep]
        }
        return dark ? [.white.opacity(0.95), Color(white: 0.62), .white.opacity(0.85), Color(white: 0.45)]
                    : [.black.opacity(0.25), .black.opacity(0.6)]
    }

    /// The accent: the colours' middle in OKLab, in its own hue, whitened
    /// and softened so it shows on the window however deep the colour is:
    /// light, never loud. Nil for no colours, or a grey with no hue.
    static func accent(_ colours: [Color], dark: Bool) -> (base: Color, light: Color, deep: Color)? {
        let labs = colours.compactMap { colour -> OKLab? in
            guard let c = NSColor(colour).usingColorSpace(.sRGB) else { return nil }
            return OKLab(r: c.redComponent, g: c.greenComponent, b: c.blueComponent)
        }
        guard !labs.isEmpty else { return nil }
        let middle = labs.count == 1 ? labs[0] : OKLab.along(labs, at: 0.5)
        let chroma = hypot(middle.a, middle.b)
        guard chroma > 0.02 else { return nil }
        let hue = atan2(middle.b, middle.a) * 180 / .pi
        // Its own colour, as much as it has, within a soft range.
        let c = min(max(chroma, leastChroma), mostChroma)
        // Whitened: light in a dark window; in a light one light enough to
        // be washed, dark enough to still show on white.
        let l = dark ? max(middle.L, 0.84) : min(max(middle.L, 0.70), 0.76)
        func colour(_ l: Double, _ c: Double) -> Color {
            let (r, g, b) = OKLab(lightness: l, chroma: c, hue: hue).srgb
            return Color(.sRGB, red: r, green: g, blue: b)
        }
        return (colour(l, c), colour(min(l + 0.08, 0.96), c * 0.55), colour(l - 0.08, c * 1.15))
    }

    /// The accent's chroma: plainly its colour, and no louder than washed.
    static let leastChroma = 0.06
    static let mostChroma = 0.11

    /// A colour halfway to white.
    static func whitened(_ colour: Color) -> Color {
        let base = NSColor(colour).usingColorSpace(.sRGB) ?? .white
        return Color(nsColor: base.blended(withFraction: 0.5, of: .white) ?? base)
    }

    /// The colours of the space on screen, as its wash wears them; none
    /// where it has no colour of its own.
    @MainActor static func colours(for browser: Browser) -> [Color] {
        switch browser.wash {
        case .colour(let index)? where Spaces.colours.indices.contains(index) && index > 0:
            return [Spaces.colours[index]]
        case .gradient(let gradient)?:
            return gradient.colours.map(SpaceColourPicker.colour)
        default:
            return []
        }
    }
}

/// How far a page has come: the page's own reckoning, or, as WebKit's
/// tends to sit near a tenth until the page is in, a steady trickle that
/// slows as it nears the end, whichever is further; all the way once it
/// stopped. Unlike Search's loading line, which lets go once the document
/// is in, it follows the page until it has loaded, its pictures too.
@MainActor
final class LoadProgress: ObservableObject {
    @Published private(set) var fraction: Double = 0
    @Published private(set) var loading = false
    private var watched: [NSKeyValueObservation] = []
    private weak var web: WKWebView?
    private var started = Date()
    private var ticking: Timer?

    /// Where the trickle stands that many seconds in: a sliver at once, a
    /// third in a second, never quite all the way.
    static func trickle(after seconds: Double) -> Double {
        let from = 0.08, to = 0.9
        return from + (to - from) * (1 - exp(-max(0, seconds) / 2.5))
    }

    func watch(_ tab: Tab) {
        guard let amount = tab.nav.chromiumProgress else { return watch(tab.built) }
        if web != nil { watch(nil) }
        loading = tab.loading
        fraction = loading ? max(0.08, amount) : 1
    }

    func watch(_ next: WKWebView?) {
        guard next !== web || (next != nil && watched.isEmpty) else { update(); return }
        watched = []
        web = next
        guard let next else { stop(); return }
        let changed: (WKWebView) -> Void = { [weak self] _ in MainActor.assumeIsolated { self?.update() } }
        watched = [
            next.observe(\.estimatedProgress, options: [.new]) { web, _ in changed(web) },
            next.observe(\.isLoading, options: [.new]) { web, _ in changed(web) },
        ]
        update()
    }

    private func update() {
        guard let web else { return }
        if web.isLoading && web.estimatedProgress < 1 {
            if !loading {
                loading = true
                started = Date()
                fraction = Self.trickle(after: 0)
                ticking?.invalidate()
                ticking = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.update() }
                }
            }
            let now = max(web.estimatedProgress, Self.trickle(after: Date().timeIntervalSince(started)))
            if now > fraction { fraction = now }
        } else if loading {
            fraction = 1
            stop()
        }
    }

    private func stop() {
        ticking?.invalidate()
        ticking = nil
        loading = false
    }

    deinit { ticking?.invalidate() }
}
