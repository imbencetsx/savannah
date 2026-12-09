import SwiftUI

// [savannah] While the page loads, a refresh as much as a link, a line of
// light along the foot of the address bar, under its words: the space's
// colours flowing along it, glowing, and let go softly once the page is
// in. Drawn over the bar and never in the way of a click; with Reduce
// Motion, the colours stand still.

struct AddressGlow: View {
    @ObservedObject var nav: Navigation
    /// The space's colours, or savannah's own where it has none.
    let colours: [Color]
    /// The bar's corners: the line keeps inside their curve.
    let corner: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var on = false

    /// Once along the line, in seconds.
    static let period = 1.4
    /// The least it shows, so a quick refresh is a glint, not a flicker.
    static let least = 0.8
    static let thickness: CGFloat = 1.5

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
            }
            .frame(width: size.width, height: size.height)
        }
        .opacity(on ? 1 : 0)
        .animation(on ? .easeOut(duration: 0.2) : .easeInOut(duration: 0.6), value: on)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onChange(of: nav.loading, initial: true) { _, loading in
            if loading {
                on = true
            } else {
                DispatchQueue.main.asyncAfter(deadline: .now() + Self.least) {
                    if !nav.loading { on = false }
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
        let given = colours.isEmpty ? own : colours
        return given + [.white.opacity(0.9)] + (given.count == 1 ? given : [])
    }

    /// savannah's colours for a space with none: cool to warm.
    static let own: [Color] = [
        Color(red: 0.30, green: 0.62, blue: 1.00),
        Color(red: 0.62, green: 0.42, blue: 1.00),
        Color(red: 1.00, green: 0.45, blue: 0.70),
    ]

    /// The colours of the space on screen, as its wash wears them.
    @MainActor static func colours(for browser: Browser) -> [Color] {
        switch browser.wash {
        case .colour(let index)? where Spaces.colours.indices.contains(index) && index > 0:
            return [Spaces.colours[index]]
        case .gradient(let gradient)?:
            return gradient.colours.map(SpaceColourPicker.colour)
        default:
            return own
        }
    }
}
