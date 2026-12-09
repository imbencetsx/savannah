import SwiftUI
import WebKit

// [savannah] While the page loads, a refresh as much as a link, the
// address bar's foot lights up from its left as far as the page has come,
// in the space's colours flowing along it, white and greys where it has none; once the page is in, the light
// runs to the end and lets go. Drawn over the bar and never in the way of
// a click; with Reduce Motion, the colours stand still.

struct AddressGlow: View {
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
        FootLight(tones: Self.tones(colours, dark: scheme == .dark), corner: corner, reach: reach, running: on)
        .opacity(on ? 1 : 0)
        .animation(on ? .easeOut(duration: 0.15) : .easeInOut(duration: 0.45), value: on)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: nav.loading, initial: true) { _, _ in progress.watch(tab.built) }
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

    /// The colours to flow between. A space's colours each with a lighter,
    /// whitened tint of itself and a white glint, so the line is seen to
    /// move. None, the window's own ink: white and greys in a dark window,
    /// a soft dark line in a light one, where white wouldn't show.
    static func tones(_ colours: [Color], dark: Bool) -> [Color] {
        guard colours.isEmpty else {
            return colours.flatMap { [$0, whitened($0)] } + [.white.opacity(0.9)]
        }
        return dark ? [.white.opacity(0.95), Color(white: 0.62), .white.opacity(0.85), Color(white: 0.45)]
                    : [.black.opacity(0.25), .black.opacity(0.6)]
    }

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

/// A light along a rounded shape's foot, the straight run between its
/// curves: the colours flowing along it, the light it throws spilling just
/// past it, lit from the left as far as `reach`. The address bar's loading
/// glow and the pinned square you're on both wear it.
struct FootLight: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tones: [Color]
    let corner: CGFloat
    /// How far along it is lit, 0 to 1.
    var reach: Double = 1
    /// Whether its colours flow; still, they stand.
    var running = true
    var thickness: CGFloat = AddressGlow.thickness
    var period: Double = AddressGlow.period

    var body: some View {
        GeometryReader { box in
            let size = box.size
            let span = max(0, size.width - corner * 2)
            TimelineView(.animation(paused: !running || reduceMotion)) { time in
                let phase = reduceMotion ? 0 : time.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: period) / period
                ZStack(alignment: .bottom) {
                    line(height: thickness * 4, span: span, phase: phase)
                        .blur(radius: 6)
                        .opacity(0.85)
                    line(height: thickness, span: span, phase: phase)
                }
                .frame(width: span, alignment: .bottom)
                .padding(AddressGlow.spill)
                .mask(alignment: .leading) {
                    LinearGradient(stops: [.init(color: .white, location: 0),
                                           .init(color: .white, location: max(0, 1 - AddressGlow.edge / max(AddressGlow.spill + span * reach, 1))),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: AddressGlow.spill + (span + AddressGlow.edge) * reach)
                }
                .offset(y: AddressGlow.spill)
                .frame(width: size.width, height: size.height, alignment: .bottom)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The flowing colours, that thick, fading out where the curves begin.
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
        let gradient = LinearGradient(colors: tones + [tones[0]], startPoint: .leading, endPoint: .trailing)
        return HStack(spacing: 0) {
            gradient.frame(width: width)
            gradient.frame(width: width)
        }
        .offset(x: -CGFloat(phase) * width)
        .frame(width: width, alignment: .leading)
        .clipped()
    }
}

/// The pinned square you're on: its icon's colour as a light running all
/// the way round its edge, corners and all, in place of the glass tinted
/// all over with it (SideGlass). An icon with no colour of its own, black
/// and white as ChatGPT's, lights it as the address bar lights a space with
/// none: whites and greys in a dark window, a soft dark line in a light one.
struct PinGlow: View {
    @Environment(\.colorScheme) private var scheme
    let colour: Color?
    let corner: CGFloat

    /// The icon's colour, all but a streak of a lighter tint of it; with
    /// none, the address bar's own.
    static func tones(_ colour: Color?, dark: Bool) -> [Color] {
        guard let colour else { return AddressGlow.tones([], dark: dark) }
        return [colour, colour, AddressGlow.whitened(colour), colour]
    }

    var body: some View {
        RimLight(tones: Self.tones(colour, dark: scheme == .dark), corner: corner)
            .transition(.opacity)
    }
}

/// A light round a rounded rectangle's whole edge: the colours, twice over,
/// drifting a little one way and back, very slowly, never spinning; a fine
/// line with a soft glow inside it, none spilling out past the edge.
struct RimLight: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tones: [Color]
    let corner: CGFloat
    /// One drift there and back, in seconds.
    var period: Double = 24
    /// How far the colours drift either way, in degrees.
    var sway: Double = 30

    /// Where the colours are at `time`: eased out and back along an arc.
    static func angle(at time: Double, period: Double, sway: Double) -> Double {
        sway * sin(time / period * 2 * .pi)
    }
    var thickness: CGFloat = AddressGlow.thickness

    /// The colours round the edge: the tones twice, closed into a ring.
    static func ring(_ tones: [Color]) -> [Color] {
        guard let first = tones.first else { return [] }
        return tones + tones + [first]
    }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { time in
            let angle = reduceMotion ? 0 : Self.angle(at: time.date.timeIntervalSinceReferenceDate
                .truncatingRemainder(dividingBy: period), period: period, sway: sway)
            let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
            let paint = AngularGradient(colors: Self.ring(tones), center: .center, angle: .degrees(angle))
            ZStack {
                shape.strokeBorder(paint, lineWidth: thickness * 5)
                    .blur(radius: 4)
                shape.strokeBorder(paint, lineWidth: thickness)
            }
            .clipShape(shape)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
