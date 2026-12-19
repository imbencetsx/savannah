import AppKit
import SwiftUI

// A space's colour, picked by seeing it (savannah): in place of Search's
// Colour… popover (SpaceLookPicker, SpaceGradient.swift), from one tagged
// line in SpaceLookPopover.show. Everything that one sets, laid out the way
// the newest browsers lay theirs:
//
// - A wheel of every colour: hue round it, from white at its middle to the
//   full colour at its rim. One dot a colour; drag one, or click to bring
//   the nearest there.
// - Under it, each colour's own shade: from black up to the colour itself.
// - + and − for a second and third colour: a gradient. None takes the
//   colour away.
// - A hand-picked palette and gradients in a row, to start from.
// - Grain on a wave that grows with it, and the gradient's way on a dial.
// - With the window as glass, its transparency, and its own Glass tuning
//   folded under them (SpaceGlassTuning).
//
// The window draws the colour exactly as picked (ExactColour.swift), and
// every change is made to the space at once, as Search's picker makes it,
// so the window is the preview; Escape still puts back what was there.

struct SpaceColourPicker: View {
    @ObservedObject var browser: Browser
    let id: UUID

    static let width: CGFloat = 304
    static let wheelSize: CGFloat = 210
    /// The lightness the palette's colours are at.
    static let lightness = 0.70
    /// The darkest the shade goes: black, near enough, with its hue kept.
    static let leastShade = 0.04

    @State private var dragging: Int?
    /// Where each dot was on the wheel, for a shade so deep its hue and
    /// colour no longer show in its hex.
    @State private var wheelPlaces: [Int: CGPoint] = [:]
    /// Its Transparency and Grain are the space's own.
    @ObservedObject private var spaceGlass = SpaceGlass.shared

    private var space: Space { browser.spaces.first { $0.id == id } ?? browser.space }

    /// The colours the wheel shows as dots: one for a plain colour, two or
    /// three for a gradient, none without a colour.
    private var dots: [String] {
        switch space.lookChoice {
        case .none: return []
        case .colour(let index): return Self.hex(ofColour: index).map { [$0] } ?? []
        case .preset, .custom:
            let colours = space.gradient?.colours ?? []
            // One colour twice is one colour (`set`).
            return Set(colours).count == 1 ? [colours[0]] : colours
        }
    }

    private var gradient: SpaceGradient? { space.gradient.flatMap { $0.usable && dots.count > 1 ? $0 : nil } }

    /// The colour last dragged or shaded: the wheel is drawn at its shade.
    @State private var focus = 0

    /// Dot INDEX's shade, or the full colour for one not there yet.
    private func shade(_ index: Int) -> Double {
        dots.indices.contains(index) ? Self.shade(of: dots[index]) : 1
    }

    /// The shade the wheel is drawn at: the colour in hand's.
    private var shade: Double { shade(min(focus, max(dots.count - 1, 0))) }

    var body: some View {
        VStack(spacing: 12) {
            wheel
            shadeSliders
            HStack {
                Text(dots.isEmpty ? "No colour" : dots.count == 1 ? dots[0] : "\(dots.count) colours")
                    .font(.system(size: 11, weight: .medium).monospaced())
                    .foregroundStyle(.white.opacity(0.6))
                Spacer()
                dotButtons
            }
            swatchRow
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    WaveSlider(value: grain, symbol: "circle.dotted", name: "Grain", wavy: true,
                               step: browser.prefs.glass ? 0.1 : 1)
                    if browser.prefs.glass && !ArdiaGlass.on(browser.prefs, space: id) {
                        WaveSlider(value: SpaceGlass.shared.clearBinding(id, browser.prefs),
                                   symbol: "square.on.square.intersection.dashed", name: "Transparency", wavy: false)
                    }
                }
                AngleDial(angle: Binding(get: { space.gradient?.angle ?? SpaceGradient.defaultAngle },
                                         set: { angle in browser.editGradient(id) { $0.angle = angle } }))
                    .disabled(gradient == nil)
                    .opacity(gradient == nil ? 0.4 : 1)
                    .help(gradient == nil ? "Add a second colour for a gradient" : "Which way the gradient runs")
            }
            if browser.prefs.glass {
                GlassStyleToggle(smoky: spaceGlass.ardiaBinding(id), other: browser.prefs.glassStyle)
            }
            if ArdiaGlass.on(browser.prefs, space: id) {
                // Ardia's glass: its own two, in place of Transparency and
                // the tuning (ArdiaGlass.swift).
                GlassSlider(name: "Intensity", value: spaceGlass.intensityBinding(id))
                    .help("How much of the colour lies on the glass")
                GlassSlider(name: "Pass-through blur", value: spaceGlass.passThroughBinding(id))
                    .help("How much of what is behind the window shows through the glass, blurred")
            } else if browser.prefs.glass {
                GlassSlider(name: "Backdrop blur", value: spaceGlass.tuneBinding(.blur, id, browser.prefs))
                    .help("How much detail shows through this space's glass background")
            }
            if SideGlass.on(browser.prefs) {
                GlassSlider(name: "Glass opacity", value: spaceGlass.controlOpacityBinding(id))
                    .help("How opaque the sidebar's address bar and tab tiles look in this space")
            }
            if browser.prefs.glass && !ArdiaGlass.on(browser.prefs, space: id) {
                SpaceGlassTuning(browser: browser, id: id)
            }
        }
        .padding(12)
        .frame(width: Self.width)
        // Dark glass whatever lies behind the popover.
        .background(Color(white: 0.08).opacity(0.85))
        .environment(\.colorScheme, .dark)
    }

    // MARK: the wheel

    private var wheel: some View {
        let size = Self.wheelSize
        return ZStack {
            Self.wheelColours(shade: shade)
                .clipShape(Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 1))
            if dots.isEmpty {
                Text("Click to give this space a colour")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.black.opacity(0.7))
                    .multilineTextAlignment(.center)
                    .frame(width: size * 0.6)
                    .allowsHitTesting(false)
            }
            ForEach(Array(dots.enumerated()), id: \.offset) { index, hex in
                Dot(colour: Self.colour(hex), first: index == 0, held: dragging == index)
                    .position(Self.point(place(index, hex), size: size))
                    .allowsHitTesting(false)
                    // Each colour on its own without the pointer: its hue
                    // round in steps, its colour more or less.
                    .accessibilityElement()
                    .accessibilityLabel("Colour \(index + 1)")
                    .accessibilityValue(Self.describe(hex))
                    .accessibilityAdjustableAction { step in
                        nudge(index, hue: step == .increment ? 1 / 24 : -1 / 24)
                    }
                    .accessibilityAction(named: "More Colour") { nudge(index, colour: 0.1) }
                    .accessibilityAction(named: "Less Colour") { nudge(index, colour: -0.1) }
            }
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { drag in
                let at = Self.place(at: drag.location, size: size)
                if dragging == nil { dragging = nearest(to: drag.location, size: size); focus = dragging ?? 0 }
                move(dragging ?? 0, to: at)
            }
            .onEnded { _ in dragging = nil })
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Colours of \(space.name)")
    }

    /// Hue round, white at the middle to the full colour at the rim, at
    /// the shade: what is under a dot is its colour.
    static func wheelColours(shade: Double) -> some View {
        ZStack {
            AngularGradient(stops: hues, center: .center)
            RadialGradient(colors: [.white, .white.opacity(0)], center: .center, startRadius: 0, endRadius: wheelSize / 2)
            Color.black.opacity(1 - shade)
        }
    }

    private static let hues: [Gradient.Stop] = stride(from: 0.0, through: 360, by: 15).map { hue in
        Gradient.Stop(color: Color(hue: hue / 360, saturation: 1, brightness: 1), location: hue / 360)
    }

    /// A dot's place, (hue, colour), from what the wheel last knew of it
    /// when its shade hides them.
    private func place(_ index: Int, _ hex: String) -> CGPoint {
        if Self.shade(of: hex) < 0.12, let known = wheelPlaces[index] { return known }
        return Self.place(of: hex)
    }

    /// The dot nearest a click, or a new one where there are none.
    private func nearest(to point: CGPoint, size: CGFloat) -> Int {
        guard !dots.isEmpty else { return 0 }
        func distance(_ index: Int) -> CGFloat {
            let at = Self.point(place(index, dots[index]), size: size)
            return hypot(at.x - point.x, at.y - point.y)
        }
        return dots.indices.min { distance($0) < distance($1) } ?? 0
    }

    /// A dot moved round the hues (a share of the circle) or in and out
    /// in colour, as a drag would move it.
    private func nudge(_ index: Int, hue: CGFloat = 0, colour: CGFloat = 0) {
        guard dots.indices.contains(index) else { return }
        let at = place(index, dots[index])
        var x = (at.x + hue).truncatingRemainder(dividingBy: 1)
        if x < 0 { x += 1 }
        move(index, to: CGPoint(x: x, y: min(max(at.y + colour, 0), 1)))
    }

    /// What VoiceOver says of a dot: where it is round the hues, how much
    /// colour it has and how deep it is.
    static func describe(_ hex: String) -> String {
        let at = place(of: hex)
        return "hue \(Int((at.x * 360).rounded())) degrees, \(Int((at.y * 100).rounded())) percent colour, "
            + "\(Int((shade(of: hex) * 100).rounded())) percent shade"
    }

    /// Dot INDEX to (hue, colour) on the wheel, at its own shade.
    private func move(_ index: Int, to at: CGPoint) {
        var colours = dots
        wheelPlaces[index] = at
        let hex = Self.hex(hue: at.x, colour: at.y, shade: shade(index))
        if colours.indices.contains(index) { colours[index] = hex } else { colours.append(hex) }
        set(colours)
    }

    /// The space's colours as these: none, one (a gradient of it twice,
    /// which draws as the colour), or a gradient of two or three.
    private func set(_ colours: [String]) {
        switch colours.count {
        case 0: browser.chooseLook(id, .none)
        case 1: browser.editGradient(id) { $0.colours = [colours[0], colours[0]] }
        default: browser.editGradient(id) { $0.colours = Array(colours.prefix(SpaceGradient.most)) }
        }
    }

    private var dotButtons: some View {
        HStack(spacing: 6) {
            GlassButton(symbol: "plus", name: "Add a Colour", enabled: dots.count < SpaceGradient.most) {
                guard let last = dots.last else { return set([Self.hex(hue: 0.6, colour: 0.7, shade: 1)]) }
                let at = place(dots.count - 1, last)
                let next = CGPoint(x: (at.x + 1 / 6).truncatingRemainder(dividingBy: 1), y: at.y)
                wheelPlaces[dots.count] = next
                focus = dots.count
                set(dots + [Self.hex(hue: next.x, colour: next.y, shade: shade(dots.count - 1))])
            }
            GlassButton(symbol: "minus", name: "Remove a Colour", enabled: dots.count > 1) {
                focus = 0
                set(Array(dots.dropLast()))
            }
            GlassButton(symbol: "circle.slash", name: "No Colour", enabled: !dots.isEmpty) {
                wheelPlaces = [:]
                set([])
            }
        }
    }

    // MARK: the shade

    /// Each colour's own shade, from black up to the colour itself, over a
    /// track of that colour's shades; with no colour, one slider, idle.
    private var shadeSliders: some View {
        VStack(spacing: 6) {
            if dots.isEmpty {
                ShadeSlider(value: .constant(1), top: Color(hue: 0.6, saturation: 0.7, brightness: 1), mark: nil)
                    .disabled(true)
                    .opacity(0.4)
            }
            ForEach(Array(dots.enumerated()), id: \.offset) { index, hex in
                let at = place(index, hex)
                ShadeSlider(value: Binding(get: { shade(index) }, set: { value in
                    guard dots.indices.contains(index) else { return }
                    focus = index
                    wheelPlaces[index] = at
                    var colours = dots
                    colours[index] = Self.hex(hue: at.x, colour: at.y, shade: max(Self.leastShade, value))
                    set(colours)
                }), top: Color(hue: at.x, saturation: at.y, brightness: 1),
                mark: dots.count > 1 ? Self.colour(hex) : nil,
                name: dots.count > 1 ? "Shade of colour \(index + 1)" : "Shade")
            }
        }
    }

    // MARK: swatches

    private var swatchRow: some View {
        ScrollViewReader { scroller in
            HStack(spacing: 4) {
                Button { withAnimation(Motion.quick) { scroller.scrollTo("start", anchor: .leading) } } label: {
                    Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold)).frame(width: 16, height: 28)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.6))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Color.clear.frame(width: 0).id("start")
                        ForEach(Self.palette, id: \.name) { pick in
                            swatch(name: pick.name, on: dots == pick.colours) {
                                if pick.colours.count == 1 {
                                    Circle().fill(Self.colour(pick.colours[0]))
                                } else {
                                    Circle().fill(LinearGradient(colors: pick.colours.map(Self.colour),
                                                                 startPoint: .topLeading, endPoint: .bottomTrailing))
                                }
                            } choose: { set(pick.colours) }
                        }
                        Color.clear.frame(width: 0).id("end")
                    }
                    .padding(.vertical, 2)
                }
                Button { withAnimation(Motion.quick) { scroller.scrollTo("end", anchor: .trailing) } } label: {
                    Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).frame(width: 16, height: 28)
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white.opacity(0.6))
            }
        }
    }

    private func swatch(name: String, on: Bool, @ViewBuilder _ fill: () -> some View,
                        choose: @escaping () -> Void) -> some View {
        Button(action: choose) {
            fill()
                .frame(width: 24, height: 24)
                .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 0.5))
                .padding(2.5)
                .overlay(Circle().strokeBorder(on ? .white.opacity(0.9) : .clear, lineWidth: 1.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    // MARK: palette

    /// The colours to start from: each hue at the most colour it holds
    /// well at the wash's lightness, two quiet ones, then gradients of
    /// neighbours that wash well together.
    static let palette: [(name: String, colours: [String])] = {
        func c(_ hue: Double, _ chroma: Double) -> String { OKLab(lightness: lightness, chroma: chroma, hue: hue).hex }
        let coral = c(32, 0.15), tangerine = c(58, 0.15), marigold = c(85, 0.14), sage = c(135, 0.07),
            emerald = c(155, 0.14), mint = c(172, 0.10), teal = c(195, 0.11), sky = c(228, 0.12),
            cobalt = c(258, 0.16), iris = c(285, 0.16), orchid = c(318, 0.15), rose = c(352, 0.15),
            slate = c(255, 0.03), sand = c(75, 0.05)
        return [
            ("Coral", [coral]), ("Tangerine", [tangerine]), ("Marigold", [marigold]), ("Sage", [sage]),
            ("Emerald", [emerald]), ("Mint", [mint]), ("Teal", [teal]), ("Sky", [sky]), ("Cobalt", [cobalt]),
            ("Iris", [iris]), ("Orchid", [orchid]), ("Rose", [rose]), ("Slate", [slate]), ("Sand", [sand]),
            ("Sunset", [rose, tangerine, marigold]), ("Aurora", [emerald, teal, iris]), ("Lagoon", [teal, cobalt]),
            ("Peach", [coral, marigold]), ("Lavender", [iris, orchid]), ("Ocean", [sky, cobalt, iris]),
            ("Forest", [sage, emerald]), ("Berry", [orchid, rose]),
        ]
    }()

    // MARK: grain

    /// The space's own grain on the glass with the window as glass
    /// (SpaceGlass); otherwise the gradient's, which is on or off.
    private var grain: Binding<Double> {
        if browser.prefs.glass {
            return SpaceGlass.shared.grainBinding(id, browser.prefs)
        }
        // On or off, past the middle or not (VoiceOver steps it whole:
        // `grainStep`).
        return Binding(get: { space.gradient?.grain == true ? 1 : 0 },
                       set: { value in
                           let on = value > 0.5
                           guard on != (space.gradient?.grain == true), !dots.isEmpty else { return }
                           // A plain colour keeps its own colour, grained:
                           // editGradient alone would start a gradient of
                           // other colours.
                           let plain: String? = if case .colour(let index) = space.lookChoice,
                               Spaces.colours.indices.contains(index) { Self.hex(of: Spaces.colours[index]) } else { nil }
                           let colours = space.gradient == nil ? plain.map { [$0, $0] } : nil
                           browser.editGradient(id) { gradient in
                               if let colours { gradient.colours = colours }
                               gradient.grain = on
                           }
                       })
    }

    // MARK: colour and place

    /// A place on the wheel, (hue, colour) each 0…1, as a point in it.
    static func point(_ at: CGPoint, size: CGFloat) -> CGPoint {
        let radius = size / 2, angle = at.x * 2 * .pi, out = min(max(at.y, 0), 1) * radius
        return CGPoint(x: radius + cos(angle) * out, y: radius + sin(angle) * out)
    }

    /// A point in the wheel as (hue, colour), held inside it.
    static func place(at point: CGPoint, size: CGFloat) -> CGPoint {
        let radius = size / 2, x = point.x - radius, y = point.y - radius
        var hue = atan2(y, x) / (2 * .pi)
        if hue < 0 { hue += 1 }
        return CGPoint(x: hue, y: min(hypot(x, y) / radius, 1))
    }

    /// Where a colour is on the wheel: (hue, colour).
    static func place(of hex: String) -> CGPoint {
        guard let rgb = NSColor(colour(hex)).usingColorSpace(.sRGB) else { return CGPoint(x: 0.5, y: 0) }
        return CGPoint(x: rgb.hueComponent, y: rgb.saturationComponent)
    }

    /// How deep a colour is: 1 the colour itself, 0 black.
    static func shade(of hex: String) -> Double {
        (NSColor(colour(hex)).usingColorSpace(.sRGB)?.brightnessComponent).map(Double.init) ?? 1
    }

    static func hex(hue: Double, colour: Double, shade: Double) -> String {
        hex(of: Color(hue: min(max(hue, 0), 0.9999), saturation: min(max(colour, 0), 1),
                      brightness: min(max(shade, 0), 1)))
    }

    static func colour(_ hex: String) -> Color { OKLab(hex: hex).map(colour) ?? .gray }

    static func colour(_ lab: OKLab) -> Color {
        let (r, g, b) = lab.srgb
        return Color(.sRGB, red: r, green: g, blue: b)
    }

    /// A plain colour's hex, from the swatch of its name.
    /// One of Spaces' plain colours as it is drawn, as a gradient's hex.
    static func hex(of colour: Color) -> String {
        let rgb = NSColor(colour).usingColorSpace(.sRGB) ?? .gray
        func byte(_ part: CGFloat) -> Int { Int((min(max(part, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(rgb.redComponent), byte(rgb.greenComponent), byte(rgb.blueComponent))
    }

    static func hex(ofColour index: Int) -> String? {
        guard Spaces.colourNames.indices.contains(index) else { return nil }
        let name = Spaces.colourNames[index]
        return SpaceGradient.swatches.first { $0.name == name }?.hex
    }
}

// MARK: - pieces

/// A colour on the wheel: white-ringed, the first a little larger.
private struct Dot: View {
    let colour: Color
    let first: Bool
    let held: Bool

    var body: some View {
        let size: CGFloat = (first ? 34 : 26) * (held ? 1.12 : 1)
        Circle()
            .fill(colour)
            .frame(width: size, height: size)
            .overlay(Circle().strokeBorder(.white, lineWidth: 3))
            .shadow(color: .black.opacity(0.3), radius: 6, y: 2)
            .animation(Motion.quick, value: held)
    }
}

/// A round button on a pane of glass, over the field.
private struct GlassButton: View {
    let symbol: String
    let name: String
    var enabled = true
    var on = false
    let run: () -> Void

    var body: some View {
        Button(action: run) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(enabled ? 0.95 : 0.35))
                .frame(width: 30, height: 30)
                .background(Circle().fill(.black.opacity(on ? 0.5 : 0.22)))
                .overlay(Circle().strokeBorder(.white.opacity(on ? 0.5 : 0), lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .help(name)
        .accessibilityLabel(name)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The shade: a track from black up to the colour itself, its knob a ring.
private struct ShadeSlider: View {
    @Binding var value: Double
    let top: Color
    /// With more than one colour, which one this is: a dot of it before
    /// the track.
    var mark: Color?
    var name = "Shade"

    var body: some View {
        HStack(spacing: 8) {
            if let mark {
                Circle().fill(mark)
                    .frame(width: 12, height: 12)
                    .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1.5))
            }
            track
        }
    }

    private var track: some View {
        GeometryReader { box in
            let width = box.size.width, height = box.size.height
            let knob: CGFloat = 20
            let at = knob / 2 + CGFloat(min(max(value, 0), 1)) * (width - knob)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: [.black, top], startPoint: .leading, endPoint: .trailing))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.14), lineWidth: 1))
                    .frame(height: 12)
                Circle()
                    .strokeBorder(.white, lineWidth: 3)
                    .frame(width: knob, height: knob)
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                    .position(x: at, y: height / 2)
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                value = Double(min(max((drag.location.x - knob / 2) / max(width - knob, 1), 0), 1))
            })
        }
        .frame(height: 22)
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(1, value + 0.1)
            case .decrement: value = max(0, value - 0.1)
            @unknown default: break
            }
        }
        .help("Shade")
    }
}

/// A slider whose track says what it sets: for grain a wave that grows
/// toward more; for anything else a plain line. Its own symbol at its start.
struct WaveSlider: View {
    @Binding var value: Double
    let symbol: String
    let name: String
    let wavy: Bool
    /// How far VoiceOver's increment and decrement go: a tenth, or the
    /// whole way for a setting that is only on or off.
    var step: Double = 0.1

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.55))
                .frame(width: 16)
            GeometryReader { box in
                let width = box.size.width, mid = box.size.height / 2
                let at = CGFloat(min(max(value, 0), 1)) * width
                ZStack(alignment: .leading) {
                    track(width: width, mid: mid).stroke(.white.opacity(0.22), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    track(width: width, mid: mid).trim(from: 0, to: CGFloat(min(max(value, 0), 1)))
                        .stroke(.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    Capsule().fill(.white)
                        .frame(width: 6, height: 22)
                        .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                        .position(x: min(max(at, 3), width - 3), y: mid)
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                    value = Double(min(max(drag.location.x / width, 0), 1))
                })
            }
            .frame(height: 26)
        }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue("\(Int((value * 100).rounded())) percent")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: value = min(1, value + step)
            case .decrement: value = max(0, value - step)
            @unknown default: break
            }
        }
        .help(name)
    }

    private func track(width: CGFloat, mid: CGFloat) -> Path {
        Path { path in
            path.move(to: CGPoint(x: 0, y: mid))
            guard wavy else { path.addLine(to: CGPoint(x: width, y: mid)); return }
            var x: CGFloat = 0
            while x <= width {
                let grow = x / max(width, 1)
                path.addLine(to: CGPoint(x: x, y: mid + sin(x / 4) * 3.5 * grow))
                x += 1
            }
        }
    }
}

/// The gradient's way, on a dial: drag round it; a tick every 15°.
struct AngleDial: View {
    @Binding var angle: Double
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        let size: CGFloat = 58
        ZStack {
            ForEach(0..<24, id: \.self) { tick in
                Circle().fill(.white.opacity(0.35))
                    .frame(width: 2.5, height: 2.5)
                    .offset(y: -size / 2 + 2)
                    .rotationEffect(.degrees(Double(tick) * 15))
            }
            Circle()
                .fill(.white.opacity(0.12))
                .overlay(Circle().strokeBorder(.white.opacity(0.18), lineWidth: 1))
                .frame(width: size - 16, height: size - 16)
            Capsule().fill(.white)
                .frame(width: 3, height: 9)
                .offset(y: -(size - 16) / 2 + 8)
                .rotationEffect(.degrees(angle))
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
            let x = drag.location.x - size / 2, y = drag.location.y - size / 2
            // 0 up, 90 right, as CSS has it; to the nearest 15°.
            var degrees = atan2(x, -y) * 180 / .pi
            if degrees < 0 { degrees += 360 }
            angle = (degrees / 15).rounded() * 15
        })
        .accessibilityElement()
        .accessibilityLabel("Gradient angle")
        .accessibilityValue("\(Int(angle)) degrees")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: angle = (angle + 15).truncatingRemainder(dividingBy: 360)
            case .decrement: angle = (angle + 345).truncatingRemainder(dividingBy: 360)
            @unknown default: break
            }
        }
    }
}

extension SpaceColourPicker {
    /// Where the popover opens: above where its menu was opened, when that
    /// was in the window's lower half, as from the column's foot; nil for
    /// Search's own edge.
    @MainActor static func edge(anchor: NSPoint?, in window: NSWindow) -> NSRectEdge? {
        guard let anchor else { return nil }
        let inWindow = window.convertPoint(fromScreen: anchor)
        return inWindow.y < window.frame.height / 2 ? .maxY : nil
    }
}

/// The space's glass: Smoky (ArdiaGlass) or the glass Settings › Glass
/// style draws, Liquid or Frosted. Two words on a pill, a ball sliding
/// under the one chosen.
struct GlassStyleToggle: View {
    @Binding var smoky: Bool
    let other: GlassStyle
    @Namespace private var ball

    var body: some View {
        HStack(spacing: 10) {
            Text("Glass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.white.opacity(0.6))
            Spacer(minLength: 0)
            HStack(spacing: 0) {
                choice("Smoky", symbol: "smoke", on: true)
                choice(other.usesLiquidGlass ? other.title : GlassStyle.frosted.title,
                       symbol: other.usesLiquidGlass ? "drop" : "snowflake", on: false)
            }
            .padding(2)
            .background(Capsule().fill(.white.opacity(0.08)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.1), lineWidth: 0.5))
        }
    }

    private func choice(_ name: String, symbol: String, on: Bool) -> some View {
        let chosen = smoky == on
        return Button {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.72)) { smoky = on }
        } label: {
            Label(name, systemImage: symbol)
                .labelStyle(.titleAndIcon)
                .font(.system(size: 11, weight: chosen ? .semibold : .regular))
                .foregroundStyle(.white.opacity(chosen ? 0.95 : 0.55))
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background {
                    if chosen {
                        Capsule().fill(.white.opacity(0.18))
                            .matchedGeometryEffect(id: "ball", in: ball)
                    }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(on ? "A soft, smoky blur, tinted by Intensity and Pass-through blur"
                 : "Settings' glass, with Transparency and Backdrop blur")
    }
}
