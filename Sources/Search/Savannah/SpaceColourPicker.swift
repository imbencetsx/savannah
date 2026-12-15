import AppKit
import SwiftUI

// A space's colour, picked by seeing it (savannah): in place of Search's
// Colour… popover (SpaceLookPicker, SpaceGradient.swift), from one tagged
// line in SpaceLookPopover.show. Everything that one sets, laid out the way
// the newest browsers lay theirs:
//
// - A field of the colours themselves, hue across and how much colour
//   down, at the lightness a space's wash is held to (OKLab.held), so what
//   is under a dot is near what the window wears. One dot a colour; drag
//   one, or click to bring the nearest there.
// - + and − for a second and third colour: a gradient. None takes the
//   colour away.
// - How strongly it shows, above the field: Subtle, Rich, Vivid.
// - The colours and ready-made gradients in a row, to start from.
// - Grain on a wave that grows with it, and the gradient's way on a dial.
// - With the window as glass, its transparency, and its own Glass tuning
//   folded under them (SpaceGlassTuning).
//
// Every change is made to the space at once, as Search's picker makes it,
// so the window is the preview; Escape still puts back what was there.

struct SpaceColourPicker: View {
    @ObservedObject var browser: Browser
    let id: UUID

    static let width: CGFloat = 304
    static let fieldHeight: CGFloat = 220
    /// Where the dots may go inside the field: clear of its edges, and of
    /// the strength buttons above and the colour buttons below.
    static let inset = EdgeInsets(top: 50, leading: 22, bottom: 50, trailing: 22)
    /// The lightness every colour of the field is at: the swatches' own.
    static let lightness = 0.70
    /// The most colour the field reaches, at its top.
    static let chroma = 0.18

    @State private var dragging: Int?
    /// Its Transparency and Grain are the space's own.
    @ObservedObject private var spaceGlass = SpaceGlass.shared

    private var space: Space { browser.spaces.first { $0.id == id } ?? browser.space }

    /// The colours the field shows as dots: one for a plain colour, two or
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

    var body: some View {
        VStack(spacing: 12) {
            field
            swatchRow
            HStack(alignment: .center, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    WaveSlider(value: grain, symbol: "circle.dotted", name: "Grain", wavy: true,
                               step: browser.prefs.glass ? 0.1 : 1)
                    if browser.prefs.glass {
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
                SpaceGlassTuning(browser: browser, id: id)
            }
        }
        .padding(12)
        .frame(width: Self.width)
        // Dark glass whatever lies behind the popover.
        .background(Color(white: 0.08).opacity(0.85))
        .environment(\.colorScheme, .dark)
    }

    // MARK: the field

    private var field: some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return GeometryReader { box in
            let size = box.size
            ZStack {
                Self.spectrum(in: size)
                DotGrid()
                if dots.isEmpty {
                    Text("Click to give this space a colour")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.85))
                        .shadow(color: .black.opacity(0.4), radius: 3)
                }
                ForEach(Array(dots.enumerated()), id: \.offset) { index, hex in
                    Dot(colour: Self.colour(hex), first: index == 0, held: dragging == index)
                        .position(Self.point(Self.place(of: hex), in: size))
                        .allowsHitTesting(false)
                        // Each colour on its own without the pointer: its
                        // hue round in steps, its colour more or less.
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
            .contentShape(shape)
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { drag in
                    let unit = Self.unit(drag.location, in: size)
                    if dragging == nil { dragging = nearest(to: unit, in: size) }
                    move(dragging ?? 0, to: unit)
                }
                .onEnded { _ in dragging = nil })
        }
        .frame(height: Self.fieldHeight)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .overlay(alignment: .top) { strengths.padding(.top, 8) }
        .overlay(alignment: .bottom) { dotButtons.padding(.bottom, 8) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Colours of \(space.name)")
    }

    /// Hue across, colour down, over the dots' room, so what is under a
    /// dot is its colour; past the room, the colours at its edges.
    static func spectrum(in size: CGSize) -> some View {
        let start = unitPoint(point(.zero, in: size), in: size), end = unitPoint(point(CGPoint(x: 1, y: 1), in: size), in: size)
        return ZStack {
            LinearGradient(stops: hues, startPoint: UnitPoint(x: start.x, y: 0.5), endPoint: UnitPoint(x: end.x, y: 0.5))
            LinearGradient(colors: [.clear, colour(OKLab(lightness: lightness, chroma: 0, hue: 0))],
                           startPoint: UnitPoint(x: 0.5, y: start.y), endPoint: UnitPoint(x: 0.5, y: end.y))
        }
    }

    private static let hues: [Gradient.Stop] = stride(from: 0.0, through: 360, by: 20).map { hue in
        Gradient.Stop(color: colour(OKLab(lightness: lightness, chroma: chroma, hue: hue)), location: hue / 360)
    }

    private static func unitPoint(_ point: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: point.x / max(size.width, 1), y: point.y / max(size.height, 1))
    }

    /// The dot nearest a click, or a new one where there are none.
    private func nearest(to unit: CGPoint, in size: CGSize) -> Int {
        guard !dots.isEmpty else { return 0 }
        func distance(_ hex: String) -> CGFloat {
            let at = Self.point(Self.place(of: hex), in: size), to = Self.point(unit, in: size)
            return hypot(at.x - to.x, at.y - to.y)
        }
        return dots.indices.min { distance(dots[$0]) < distance(dots[$1]) } ?? 0
    }

    /// A dot moved round the hues (a share of the circle) or up and down
    /// the field's colour, as a drag would move it.
    private func nudge(_ index: Int, hue: CGFloat = 0, colour: CGFloat = 0) {
        guard dots.indices.contains(index) else { return }
        let at = Self.place(of: dots[index])
        var x = (at.x + hue).truncatingRemainder(dividingBy: 1)
        if x < 0 { x += 1 }
        move(index, to: CGPoint(x: x, y: min(max(at.y - colour, 0), 1)))
    }

    /// What VoiceOver says of a dot: where it is round the hues, and how
    /// much colour it has.
    static func describe(_ hex: String) -> String {
        let at = place(of: hex)
        return "hue \(Int((at.x * 360).rounded())) degrees, \(Int(((1 - at.y) * 100).rounded())) percent colour"
    }

    private func move(_ index: Int, to unit: CGPoint) {
        var colours = dots
        let hex = Self.hex(at: unit)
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
                guard let last = dots.last.flatMap(OKLab.init(hex:)) else { return set([Self.hex(at: CGPoint(x: 0.6, y: 0.3))]) }
                let hue = (Self.hue(of: last) + 60).truncatingRemainder(dividingBy: 360)
                set(dots + [OKLab(lightness: Self.lightness, chroma: max(last.chroma, 0.1), hue: hue).hex])
            }
            GlassButton(symbol: "minus", name: "Remove a Colour", enabled: dots.count > 1) { set(Array(dots.dropLast())) }
            GlassButton(symbol: "circle.slash", name: "No Colour", enabled: !dots.isEmpty) { set([]) }
        }
    }

    // MARK: strength

    private var strengths: some View {
        let current = space.washStrength
        let symbols: [SpaceStrength: String] = [.subtle: "drop", .rich: "drop.halffull", .vivid: "drop.fill", .bold: "paintbrush.fill"]
        return HStack(spacing: 4) {
            ForEach(SpaceStrength.allCases, id: \.self) { strength in
                GlassButton(symbol: symbols[strength] ?? "drop", name: strength.name, enabled: !dots.isEmpty,
                            on: current == strength) {
                    browser.setSpaceStrength(id, to: strength)
                }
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
                        ForEach(Spaces.colours.indices.dropFirst(), id: \.self) { index in
                            swatch(name: Spaces.colourNames[index], on: space.lookChoice == .colour(index)) {
                                Circle().fill(Spaces.colours[index])
                            } choose: { browser.chooseLook(id, .colour(index)) }
                        }
                        ForEach(SpaceGradient.presets.indices, id: \.self) { at in
                            let preset = SpaceGradient.presets[at]
                            swatch(name: preset.name, on: space.lookChoice == .preset(at)) {
                                Circle().fill(LinearGradient(stops: preset.gradient.stops(count: 8),
                                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                            } choose: { browser.chooseLook(id, .preset(at)) }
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

    /// A place in the dots' room (0…1 each way) as a point in the field.
    static func point(_ unit: CGPoint, in size: CGSize) -> CGPoint {
        CGPoint(x: inset.leading + unit.x * max(0, size.width - inset.leading - inset.trailing),
                y: inset.top + unit.y * max(0, size.height - inset.top - inset.bottom))
    }

    /// A point in the field as a place in the dots' room, held inside it.
    static func unit(_ point: CGPoint, in size: CGSize) -> CGPoint {
        let width = max(1, size.width - inset.leading - inset.trailing)
        let height = max(1, size.height - inset.top - inset.bottom)
        return CGPoint(x: min(max((point.x - inset.leading) / width, 0), 1),
                       y: min(max((point.y - inset.top) / height, 0), 1))
    }

    static func place(of hex: String) -> CGPoint {
        guard let lab = OKLab(hex: hex) else { return CGPoint(x: 0.5, y: 0.5) }
        return CGPoint(x: hue(of: lab) / 360, y: 1 - min(lab.chroma / chroma, 1))
    }

    static func hex(at unit: CGPoint) -> String {
        OKLab(lightness: lightness, chroma: (1 - unit.y) * chroma, hue: unit.x * 360).hex
    }

    static func hue(of lab: OKLab) -> Double {
        let degrees = atan2(lab.b, lab.a) * 180 / .pi
        return degrees < 0 ? degrees + 360 : degrees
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

/// A colour on the field: white-ringed, the first a little larger.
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

/// The field's faint grid of dots, for its depth.
private struct DotGrid: View {
    var body: some View {
        Canvas { context, size in
            let step: CGFloat = 12
            var dots = Path()
            var y = step / 2
            while y < size.height {
                var x = step / 2
                while x < size.width {
                    dots.addEllipse(in: CGRect(x: x - 0.6, y: y - 0.6, width: 1.2, height: 1.2))
                    x += step
                }
                y += step
            }
            context.fill(dots, with: .color(.white.opacity(0.16)))
        }
        .allowsHitTesting(false)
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
