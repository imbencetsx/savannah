import AppKit
import SwiftUI

// [savannah] The welcome's stage, as Arc, Zen and Dia set theirs: behind the
// pane of glass, a savanna's evening, soft lights of sun, dusk and grass
// drifting slowly under a fine grain, in the colour picked for the space
// once one is (WelcomeLooks); the icon rising in with a glow that breathes;
// the name set down a letter at a time; and the page dots, the one you're
// on drawn out long. With Reduce Motion it all stands still. Hooked into
// Search's WelcomePanel (Welcome.swift) from tagged lines.

/// How the welcome looks. Search's plain welcome is the default.
enum WelcomeStyle {
    static let key = "welcome.stage"
    static var stage: Bool {
        get { Store.settings.bool(forKey: key) }
        set { Store.settings.set(newValue, forKey: key) }
    }
    static var plain: Bool { !stage }
}

/// The lights behind the welcome, drifting.
struct WelcomeBackdrop: View {
    @ObservedObject var browser: Browser
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The savanna at dusk: its sun in oranges, its grass in greens.
    static let evening: [Color] = [
        Color(red: 0.98, green: 0.58, blue: 0.20),
        Color(red: 0.24, green: 0.70, blue: 0.38),
        Color(red: 0.95, green: 0.42, blue: 0.16),
        Color(red: 0.55, green: 0.80, blue: 0.30),
        Color(red: 0.10, green: 0.52, blue: 0.36),
    ]

    /// The lights' colours: the space's, each with a lighter tint of
    /// itself, once one is picked; the evening's until then.
    static func lights(_ picked: [Color]) -> [Color] {
        guard !picked.isEmpty else { return evening }
        let tinted = picked.flatMap { [$0, AddressGlow.whitened($0)] }
        return Array((tinted + tinted + tinted).prefix(5))
    }

    /// Where light `index` is at `time`, as fractions of the stage: each
    /// on a slow loop of its own, never quite repeating with the others.
    static func spot(_ index: Int, at time: Double) -> CGPoint {
        let speed = 0.045 + Double(index) * 0.011
        let phase = Double(index) * 1.7
        let x = 0.5 + 0.38 * sin(time * speed + phase)
        let y = 0.5 + 0.34 * cos(time * speed * 1.3 + phase * 0.8)
        return CGPoint(x: x, y: y)
    }

    var body: some View {
        if WelcomeStyle.plain {
            Palette.ground // Search's, plain
        } else {
            stage
        }
    }

    private var stage: some View {
        let lights = Self.lights(AddressGlow.colours(for: browser))
        let dark = scheme == .dark
        return ZStack {
            (dark ? Color(red: 0.05, green: 0.05, blue: 0.08) : Color(red: 0.98, green: 0.96, blue: 0.93))
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
                let time = reduceMotion ? 40 : context.date.timeIntervalSinceReferenceDate
                Canvas { canvas, size in
                    let reach = max(size.width, size.height)
                    for (index, colour) in lights.enumerated() {
                        let spot = Self.spot(index, at: time)
                        let centre = CGPoint(x: spot.x * size.width, y: spot.y * size.height)
                        let radius = reach * (0.34 + 0.05 * Double(index % 3))
                        let rect = CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2)
                        canvas.fill(Path(ellipseIn: rect),
                                    with: .radialGradient(Gradient(colors: [colour.opacity(dark ? 0.55 : 0.5), colour.opacity(0)]),
                                                          center: centre, startRadius: 0, endRadius: radius))
                    }
                }
            }
            .blur(radius: 40)
            .animation(.easeInOut(duration: 1.2), value: lights.count)
            WelcomeGrain()
                .opacity(dark ? 0.22 : 0.16)
                .blendMode(.overlay)
        }
        .overlay(alignment: .bottom) {
            if dark {
                LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 140)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A fine grain over the lights, so they read as light on paper, not a
/// screen's gradient: one small tile of noise, made once, laid over and over.
struct WelcomeGrain: View {
    static let tile: NSImage = {
        let side = 160
        let image = NSImage(size: NSSize(width: side, height: side))
        image.lockFocus()
        var generator = SystemRandomNumberGenerator()
        for x in 0..<side {
            for y in 0..<side {
                let level = CGFloat(UInt8.random(in: 0...255, using: &generator)) / 255
                NSColor(white: level, alpha: 0.5).setFill()
                NSRect(x: x, y: y, width: 1, height: 1).fill()
            }
        }
        image.unlockFocus()
        return image
    }()

    var body: some View {
        Image(nsImage: Self.tile)
            .resizable(resizingMode: .tile)
            .allowsHitTesting(false)
    }
}

/// The app's own icon, still, on the plain welcome.
struct WelcomeMark: View {
    var size: CGFloat = 84

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The app's icon, rising into place with a glow behind it that breathes.
struct WelcomeIcon: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false
    @State private var breathing = false
    var size: CGFloat = 84

    var body: some View {
        Image(nsImage: NSApp.applicationIconImage)
            .resizable()
            .frame(width: size, height: size)
            .background {
                Circle()
                    .fill(RadialGradient(colors: [WelcomeBackdrop.evening[0].opacity(0.75), .clear],
                                         center: .center, startRadius: 0, endRadius: size * 0.9))
                    .frame(width: size * 1.9, height: size * 1.9)
                    .scaleEffect(breathing ? 1.08 : 0.92)
                    .opacity(breathing ? 0.95 : 0.6)
                    .blur(radius: 12)
            }
            .scaleEffect(shown ? 1 : 0.6)
            .offset(y: shown ? 0 : 18)
            .opacity(shown ? 1 : 0)
            .onAppear {
                if reduceMotion { shown = true; return }
                withAnimation(.spring(response: 0.7, dampingFraction: 0.62).delay(0.1)) { shown = true }
                withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true).delay(0.8)) { breathing = true }
            }
            .accessibilityHidden(true)
    }
}

/// A title set down a letter at a time, each rising and coming into focus.
struct WelcomeTitle: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String
    var size: CGFloat = WelcomeSerif.titleSize
    @State private var shown = false

    /// When letter `index` starts in, in seconds after the title appears.
    static func delay(_ index: Int) -> Double { 0.35 + Double(index) * 0.045 }

    var body: some View {
        // Each letter of the inflated serif (WelcomeSerif) in its place.
        let line = WelcomeSerif.line(text, size: size)
        ZStack(alignment: .topLeading) {
            ForEach(Array(line.glyphs.enumerated()), id: \.offset) { index, glyph in
                // Each letter puffs up round its own middle as it comes.
                let box = glyph.boundingRect
                InflatedOutline(path: glyph, size: size, puff: shown ? 1 : 0)
                    .foregroundStyle(Palette.ink)
                    .scaleEffect(shown ? 1 : WelcomeSerif.puffFrom,
                                 anchor: UnitPoint(x: box.midX / max(line.size.width, 1), y: box.midY / max(line.size.height, 1)))
                    .animation(reduceMotion ? nil : WelcomeSerif.puff.delay(Self.delay(index)), value: shown)
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown ? 0 : 10)
                    .blur(radius: shown ? 0 : 6)
                    .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8).delay(Self.delay(index)),
                               value: shown)
            }
        }
        .frame(width: line.size.width, height: line.size.height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isHeader)
        .onAppear { shown = true }
    }
}

/// The welcome's page dots: the one you're on drawn out into a short bar.
struct WelcomeDots: View {
    let pages: Int
    let page: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<pages, id: \.self) { index in
                // Search's plain dots, all round, unless the stage is on.
                Capsule()
                    .fill(index == page ? Palette.ink : (WelcomeStyle.plain ? Palette.faint.opacity(0.6) : WelcomeContrast.quiet.opacity(0.72)))
                    .frame(width: index == page && !WelcomeStyle.plain ? 20 : 6, height: 6)
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.75), value: page)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(page + 1) of \(pages)")
    }
}

/// The colour of the first space, picked on the welcome: the stage's
/// lights turn to it at once.
struct WelcomeColour: View {
    @ObservedObject var browser: Browser

    var body: some View {
        let space = browser.space
        let current: Int? = switch space.look {
        case .colour(let index)?: index
        case .gradient?: nil
        case nil: 0
        }
        VStack(alignment: .leading, spacing: 6) {
            ColourSwatches(selected: current) { index in
                withAnimation(.easeInOut(duration: 0.8)) { browser.setSpaceColour(space.id, to: index) }
            }
            if !browser.showsSpaces {
                Text("This colour will show when Spaces is on.")
                    .font(.system(size: 12))
                    .foregroundStyle(WelcomeContrast.detail)
            }
        }
    }
}
