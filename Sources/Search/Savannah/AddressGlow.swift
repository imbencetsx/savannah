import SwiftUI
import WebKit

// [savannah] While the page loads, a refresh as much as a link, the
// address bar's rim lights up from its left as far as the page has come,
// in the accent colour's shades flowing along it; once the page is in, the light
// runs to the end and lets go. Drawn over the bar and never in the way of
// a click; with Reduce Motion, the colours stand still.

struct AddressGlow: View {
    @ObservedObject var nav: Navigation
    /// The tab whose page it follows: its view is read as a load starts.
    let tab: Tab
    /// The colours flowing along it: the accent's, as Search's loading line
    /// wears it.
    let colours: [Color]
    /// The bar's corners: the light keeps to their curve.
    let corner: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StateObject private var progress = LoadProgress()
    @State private var on = false
    /// How far the light reaches, 0 to 1, as drawn.
    @State private var reach: Double = 0

    /// Once along the bar, in seconds.
    static let period = 1.4
    static let thickness: CGFloat = 1.5
    /// How soft the light's leading edge is, in points.
    static let edge: CGFloat = 36

    var body: some View {
        GeometryReader { box in
            let size = box.size
            let rim = RoundedRectangle(cornerRadius: corner, style: .continuous)
            TimelineView(.animation(paused: !on || reduceMotion)) { time in
                let phase = reduceMotion ? 0 : time.date.timeIntervalSinceReferenceDate
                    .truncatingRemainder(dividingBy: Self.period) / Self.period
                // The light it throws, spilling past the bar, then the rim
                // itself: the colours flowing along the bar's edge, lit at
                // its foot and fading up its rounded ends.
                ZStack {
                    lit(rim, width: Self.thickness * 4, size: size, phase: phase)
                        .blur(radius: 6)
                        .opacity(0.85)
                    lit(rim, width: Self.thickness, size: size, phase: phase)
                }
                // As far as the page has come, from the left.
                .mask(alignment: .leading) {
                    LinearGradient(stops: [.init(color: .white, location: 0),
                                           .init(color: .white, location: max(0, 1 - Self.edge / max(size.width * reach, 1))),
                                           .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: (size.width + Self.edge) * reach)
                }
            }
            .frame(width: size.width, height: size.height)
        }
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

    /// The flowing colours on the bar's edge, that thick, brightest at its
    /// foot.
    private func lit(_ rim: RoundedRectangle, width: CGFloat, size: CGSize, phase: Double) -> some View {
        flow(width: size.width, phase: phase)
            .mask(rim.strokeBorder(lineWidth: width))
            .mask(LinearGradient(stops: [.init(color: .clear, location: 0.15),
                                         .init(color: .white.opacity(0.35), location: 0.55),
                                         .init(color: .white, location: 1)],
                                 startPoint: .top, endPoint: .bottom))
    }

    /// The colours running along: the gradient twice, side by side, slid
    /// by `phase` of its width, so it flows without a seam.
    private func flow(width: CGFloat, phase: Double) -> some View {
        let tones = Self.tones(colours)
        let gradient = LinearGradient(colors: tones + [tones[0]], startPoint: .leading, endPoint: .trailing)
        return HStack(spacing: 0) {
            gradient.frame(width: width)
            gradient.frame(width: width)
        }
        .offset(x: -CGFloat(phase) * width)
        .frame(width: width, alignment: .leading)
        .clipped()
    }

    /// The colours to flow between, with a white glint among them so the
    /// line is seen to move even in one plain colour.
    static func tones(_ colours: [Color]) -> [Color] {
        let given = colours.isEmpty ? accent() : colours
        return given + [.white.opacity(0.9)] + (given.count == 1 ? given : [])
    }

    /// The accent colour, as Search's loading line takes it, in three
    /// shades: deeper, itself, lighter.
    static func accent(_ base: NSColor = .controlAccentColor) -> [Color] {
        let colour = base.usingColorSpace(.sRGB) ?? .systemBlue
        return [colour.blended(withFraction: 0.25, of: .black) ?? colour,
                colour,
                colour.blended(withFraction: 0.45, of: .white) ?? colour].map { Color(nsColor: $0) }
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
