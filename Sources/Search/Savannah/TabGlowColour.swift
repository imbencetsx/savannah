import AppKit
import SwiftUI

// [savannah] The lit tab as Ardia works it out, line for line
// (github.com/ardia-browser/ardia, 0.3.0 at 5d824be, crates/ardia-theme):
// a space in a colour is Ardia's custom theme (profile_theme.rs
// `Theme::custom`, `ProfileTheme::shown`, `ThemeLook::opaque_tint`,
// `readable_dark`, `darkened`, `arc_area`, `visible_selection`,
// `ink_at_contrast`), a space with none its plain one (`Theme::preset`), and
// the sidebar's roles are then `sidebar_ink`'s (`tinted`): where the sidebar
// wants the other ink, its hover, hairline and glow are the other
// appearance's. Ardia's settings as they come: spaces follow the app's
// appearance (LookSource::App), text adapts to the colour, Full glow.
// Ardia's colours are f32, its looks f64; so are these, so that every byte
// comes out as Ardia's. Tests/savannah/ardia-tab-check writes what Ardia's
// own code gives, and TabGlowTests holds this to it.
extension TabGlow {
    /// Ardia's RgbaColor: sRGB, f32, straight alpha.
    struct RGBA: Equatable {
        var r, g, b, a: Swift.Float

        static let white = RGBA(r: 1, g: 1, b: 1, a: 1)
        static let black = RGBA(r: 0, g: 0, b: 0, a: 1)
        static let clear = RGBA(r: 0, g: 0, b: 0, a: 0)
        static func white(_ a: Swift.Float) -> RGBA { RGBA(r: 1, g: 1, b: 1, a: a) }
        static func black(_ a: Swift.Float) -> RGBA { RGBA(r: 0, g: 0, b: 0, a: a) }

        func with(alpha: Swift.Float) -> RGBA { RGBA(r: r, g: g, b: b, a: alpha) }
        var opaque: RGBA { with(alpha: 1) }

        var bytes: [UInt8] { [r, g, b, a].map(Self.byte) }
        init(bytes: [UInt8]) {
            self.init(r: Swift.Float(bytes[0]) / 255, g: Swift.Float(bytes[1]) / 255, b: Swift.Float(bytes[2]) / 255, a: Swift.Float(bytes[3]) / 255)
        }
        var quantized: RGBA { RGBA(bytes: bytes) }

        static func unit(_ v: Swift.Float) -> Swift.Float { v.isNaN ? 0 : min(max(v, 0), 1) }
        static func byte(_ v: Swift.Float) -> UInt8 { UInt8((Double(unit(v)) * 255).rounded()) }

        func over(_ under: RGBA) -> RGBA {
            let top = Double(Self.unit(a)), bottom = Double(Self.unit(under.a))
            let alpha = top + bottom * (1 - top)
            guard alpha > 0 else { return .clear }
            func mix(_ t: Swift.Float, _ u: Swift.Float) -> Swift.Float { Swift.Float((Double(t) * top + Double(u) * bottom * (1 - top)) / alpha) }
            return RGBA(r: mix(r, under.r), g: mix(g, under.g), b: mix(b, under.b), a: Swift.Float(alpha))
        }

        var luminance: Swift.Float {
            func channel(_ v: Swift.Float) -> Double {
                let s = Double(Self.unit(v))
                return s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4)
            }
            return Swift.Float(0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b))
        }

        func contrast(_ other: RGBA) -> Swift.Float {
            let (x, y) = (Double(luminance), Double(other.luminance))
            return Swift.Float((max(x, y) + 0.05) / (min(x, y) + 0.05))
        }

        var isLight: Bool {
            let l = Double(luminance)
            return 1.05 / (l + 0.05) < (l + 0.05) / 0.05
        }

        var lightness: Swift.Float { Swift.Float(ArdiaColour.oklab([Double(r), Double(g), Double(b)])[0]) }

        var color: Color { Color(.sRGB, red: Double(r), green: Double(g), blue: Double(b), opacity: Double(a)) }

        init(r: Swift.Float, g: Swift.Float, b: Swift.Float, a: Swift.Float) {
            self.r = r; self.g = g; self.b = b; self.a = a
        }

        /// A colour as `unit_color` makes it from a look's f64 channels.
        init(unit c: [Double]) {
            self.init(r: Swift.Float(ArdiaColour.clamp01(c[0])), g: Swift.Float(ArdiaColour.clamp01(c[1])),
                      b: Swift.Float(ArdiaColour.clamp01(c[2])), a: 1)
            self = quantized
        }
    }

    /// The sidebar's lit row and the roles about it, as Ardia's palette
    /// holds them.
    struct Lit: Equatable {
        /// The sidebar dark (Ardia's theme's, which may not be the app's).
        var dark: Bool
        /// The space's colours taken down, light ones on a dark app.
        var darkened: Bool
        /// The sidebar behind the rows at its two ends.
        var tint: [RGBA]
        /// The sidebar's ink white (`sidebar_ink`), its titles and icons.
        var sidebarDark: Bool
        var fill: RGBA
        var ink: RGBA
        var hover: RGBA
        var borderTop: RGBA
        var borderBottom: RGBA
        var shadow: RGBA
        var shadowRadius: Swift.Float
        /// The sidebar's quiet ink (titles at rest, headings): its ink, as
        /// strong as it must be to read at 4.5 : 1 (Ardia's
        /// `sidebar_ink_opacity`, savannah's floor).
        var quiet: RGBA = .white
        /// The theme's hue (`power_up_hue`: a look's `accent`, its middle),
        /// and a pin folder's colours from it on this sidebar (ArdiaFolder).
        var accent: RGBA = Self.plainAccent
        var folder = ArdiaFolder.Palette(stroke: .white, face: .black, insideTop: .black, insideBottom: .black)

        /// The Neutral preset's hue.
        static let plainAccent = RGBA(bytes: [0x80, 0x80, 0x80, 0xA6])

        /// The folder's colours worked out for this sidebar.
        func withFolder() -> Lit {
            var lit = self
            lit.folder = ArdiaFolder.palette(tint: nil, dark: sidebarDark, profileTint: accent, backdrops: tint)
            return lit
        }
    }

    /// The tokens a sidebar's tab roles come from (tokens.rs, dark and light).
    struct Roles {
        var tabHover: RGBA
        var tabSelected: RGBA
        var tabSelectedText: RGBA
        var border: (RGBA, RGBA)
        var shadow: RGBA
        var shadowRadius: Swift.Float

        static func base(dark: Bool) -> Roles {
            dark ? Roles(tabHover: .white(0.16), tabSelected: RGBA(r: 18 / 255, g: 18 / 255, b: 18 / 255, a: 0.5),
                         tabSelectedText: .white, border: (.white(0.15), .white(0.15)),
                         shadow: .white(0.15), shadowRadius: 15)
                 : Roles(tabHover: .white(0.55), tabSelected: .white(0.7), tabSelectedText: .black,
                         border: (.white(0.98), .black(0.06)), shadow: .black(0.12), shadowRadius: 12.5)
        }
    }

    static let arcSelectedFillDark = RGBA.white(0.24)
    static let arcSelectedFillLight = RGBA.white(0.8)
    static let sidebarTextContrast: Swift.Float = 4.5
    static let minSelectionLightness: Swift.Float = 0.06
    static let maxFallbackAlpha: Swift.Float = 0.5

    /// A space's colours as Ardia's ThemeLook: its stops, Intensity,
    /// Pass-through blur (translucency) and angle.
    struct ThemeLook: Equatable {
        var stops: [[Double]] // r, g, b, a
        var intensity: Double
        var translucency: Double
        var angle: Double = 135

        static let darkenedKeep = 0.4
        static let samplePoints = [0.0, 0.5, 1.0]
        static let minBlackTextContrast = 3.0
        static let minWhiteTextContrast = 2.0
        static let baseReach = 0.75

        var layerAlpha: Double {
            1 - ArdiaColour.clamp01(translucency) * (1 - Self.arcLayerAlpha(intensity))
        }

        func underlayAlpha(dark: Bool) -> Double {
            let arc = min(Self.arcLayerAlpha(intensity), 0.5)
            return ArdiaColour.clamp01(translucency) * (dark ? 0.35 * arc : arc)
        }

        static func arcLayerAlpha(_ intensity: Double) -> Double { 0.2 + 0.55 * ArdiaColour.clamp01(intensity) }

        static func underGrey(_ underlay: Double, dark: Bool) -> Double {
            let u = ArdiaColour.clamp01(underlay)
            let blur = dark ? 0.16 : 0.92
            return (dark ? 0 : 1) * u + blur * (1 - u)
        }

        func area(_ x: Double, _ y: Double) -> [Double] {
            ArdiaColour.arcArea(stops, angle: angle, x: x, y: y, width: 1, height: 1)
        }

        func composite(dark: Bool, _ x: Double, _ y: Double) -> [Double] {
            let a = layerAlpha
            let under = Self.underGrey(underlayAlpha(dark: dark), dark: dark)
            return area(x, y).map { a * ArdiaColour.clamp01($0) + (1 - a) * under }
        }

        func opaqueTint(dark: Bool) -> [RGBA] {
            [RGBA(unit: composite(dark: dark, 0, 0)), RGBA(unit: composite(dark: dark, 1, 1))]
        }

        func luminance(dark: Bool) -> Double {
            var sum = 0.0
            for x in Self.samplePoints {
                for y in Self.samplePoints {
                    sum += ArdiaColour.unitRelativeLuminance(composite(dark: dark, x, y))
                }
            }
            return sum / Double(Self.samplePoints.count * Self.samplePoints.count)
        }

        func readableDark(_ dark: Bool) -> Bool {
            let y = luminance(dark: dark)
            let blackText = (y + 0.05) / 0.05
            let whiteText = 1.05 / (y + 0.05)
            return dark ? !(whiteText < Self.minWhiteTextContrast && blackText > whiteText)
                        : blackText < Self.minBlackTextContrast && whiteText > blackText
        }

        func darkened(_ keep: Double) -> ThemeLook {
            var look = self
            look.stops = stops.map { [$0[0] * keep, $0[1] * keep, $0[2] * keep, $0[3]] }
            return look
        }

        /// `ProfileTheme::shown` for a look of mode Auto with no dark look of
        /// its own, following the app (LookSource::App).
        func shown(appDark: Bool) -> (look: ThemeLook, dark: Bool, darkened: Bool) {
            let darken = appDark && !readableDark(true)
            let look = darken ? darkened(Self.darkenedKeep) : self
            return (look, look.readableDark(appDark), darken)
        }
    }

    /// `Theme::custom` then `sidebar_ink`, with text adapting to the colour.
    static func lit(_ look: ThemeLook, appDark: Bool) -> Lit {
        let shown = look.shown(appDark: appDark)
        return resolved(dark: shown.dark, darkened: shown.darkened, tint: shown.look.opaqueTint(dark: shown.dark),
                        accent: RGBA(unit: shown.look.area(0.5, 0.5)))
    }

    /// The sidebar's roles over TINT, the sidebar at its two ends.
    static func resolved(dark: Bool, darkened: Bool, tint: [RGBA], accent: RGBA) -> Lit {
        // `tinted`: the sidebar wants the other ink, so the other roles.
        let own: RGBA = dark ? .white : .black
        let sidebarInk = ink(on: tint, dark: dark, floor: sidebarTextContrast)
        let roles = Roles.base(dark: sidebarInk == own ? dark : !dark)
        let fill = selected(dark: dark, ink: sidebarInk, tint)
        return Lit(dark: dark, darkened: darkened, tint: tint, sidebarDark: sidebarInk == .white, fill: fill,
                   ink: titleInk(sidebarInk, fill: fill, tint), hover: visibleHover(roles.tabHover, ink: sidebarInk, tint),
                   borderTop: roles.border.0, borderBottom: roles.border.1,
                   shadow: roles.shadow, shadowRadius: roles.shadowRadius,
                   quiet: quietInk(sidebarInk, tint), accent: accent).withFolder()
    }

    /// The quiet ink's own strength, as savannah's rows have it (Greys'
    /// muted), raised until it reads.
    static func quietInk(_ ink: RGBA, _ tint: [RGBA]) -> RGBA {
        let from = ink == .white ? 53 : 45
        for step in from...100 {
            let c = overlay(ink, step: step)
            if tint.allSatisfy({ backdropOver(c, $0).contrast($0.opaque) >= sidebarTextContrast }) { return c }
        }
        return ink
    }

    /// The lit row's fill. Dark, Ardia's `tab_selected` (0.3.0,
    /// profile_theme/selection.rs): white at 0.24, toned or turned until the
    /// sidebar's own ink reads on it. Light, Ardia's white at 0.8 lifted with
    /// black until it shows; and where that title wouldn't read, or the
    /// sidebar's ink is white, Ardia's dark way under that ink (savannah's:
    /// Ardia's light sidebar put a black title among white ones).
    static func selected(dark: Bool, ink: RGBA, _ tint: [RGBA]) -> RGBA {
        if dark { return selectionUnderInk(arcSelectedFillDark, ink: ink, tint) }
        let lifted = visible(arcSelectedFillLight, fallback: .black, tint)
        if ink == .black, reads(lifted, ink: ink, tint) { return lifted }
        return selectionUnderInk(arcSelectedFillLight, ink: ink, tint)
    }

    static func reads(_ fill: RGBA, ink: RGBA, _ tint: [RGBA]) -> Bool {
        tint.allSatisfy { ink.contrast(backdropOver(fill, $0)) >= sidebarTextContrast }
    }

    /// Ardia's `selection_under_ink`, and the fill must show as well as
    /// read (savannah's: Ardia kept a white at 0.24 that read but all but
    /// vanished on a pale sidebar, where the white now goes on up).
    static func selectionUnderInk(_ fill: RGBA, ink: RGBA, _ tint: [RGBA]) -> RGBA {
        func seen(_ c: RGBA) -> Bool { lightnessDelta(c, tint) >= minSelectionLightness }
        if reads(fill, ink: ink, tint), seen(fill) { return fill }
        let steps = Int((Double(fill.a) * 100).rounded())
        if let toned = (0..<steps).reversed().lazy.map({ overlay(fill, step: $0) }).first(where: { reads($0, ink: ink, tint) }),
           seen(toned) { return toned }
        let under: RGBA = ink.isLight ? .black : .white
        let most = Int((Double(maxFallbackAlpha) * 100).rounded())
        if let fallback = (1...most).lazy.map({ overlay(under, step: $0) }).first(where: { reads($0, ink: ink, tint) && seen($0) }) {
            return fallback
        }
        let fallback = visible(fill, fallback: under, tint)
        if seen(fallback), reads(fallback, ink: ink, tint) { return fallback }
        // Ends too far apart for one fill to show on both (savannah's): the
        // white or black that shows most on the end it shows least on, and
        // still reads.
        let candidates = [fill] + (1...most).flatMap { [overlay(.white, step: $0), overlay(.black, step: $0)] }
        if let best = candidates.filter({ reads($0, ink: ink, tint) }).max(by: { lightnessDelta($0, tint) < lightnessDelta($1, tint) }) {
            return best
        }
        // Nothing that light reads (black to white, say): as much of the
        // other ink under it as it takes, so the title keeps the sidebar's.
        return (most + 1...100).lazy.map { overlay(under, step: $0) }.first { reads($0, ink: ink, tint) } ?? under
    }

    /// The least title contrast the sidebar's own ink may keep on the lit
    /// row (Ardia's MIN_INK_CONTRAST) before the title takes the other.
    static let minInkContrast: Swift.Float = 3

    /// The lit row's title: the sidebar's own ink, as every other row's,
    /// unless it can't read there at all.
    static func titleInk(_ sidebarInk: RGBA, fill: RGBA, _ tint: [RGBA]) -> RGBA {
        // savannah's: never a title in the other ink among the sidebar's;
        // the fill under it is turned until it reads (selectionUnderInk).
        sidebarInk
    }

    /// INK as faint as Ardia has it (at 0.5), raised until it reads at
    /// FLOOR on the sidebar (savannah's: a chevron all but lost on a
    /// gradient's far end).
    static func faint(_ ink: RGBA, from step: Int = 50, floor: Swift.Float, _ tint: [RGBA]) -> RGBA {
        for at in step...100 {
            let c = overlay(ink, step: at)
            if tint.allSatisfy({ backdropOver(c, $0).contrast($0.opaque) >= floor }) { return c }
        }
        return ink
    }

    /// How far a row under the pointer stands off the sidebar (savannah's:
    /// Ardia's white at 0.55 all but vanished on a pale light sidebar).
    static let leastHover: Swift.Float = 0.03
    static let mostHoverLift = 20

    /// Ardia's `tab_hover`, lifted with the sidebar's ink until it shows.
    static func visibleHover(_ hover: RGBA, ink: RGBA, _ tint: [RGBA]) -> RGBA {
        func seen(_ c: RGBA) -> Bool { lightnessDelta(c, tint) >= leastHover }
        if tint.isEmpty || seen(hover) { return hover }
        for step in 1...mostHoverLift where seen(overlay(ink, step: step)) { return overlay(ink, step: step) }
        return overlay(ink, step: mostHoverLift)
    }

    /// `Theme::preset`: a space with no colour of its own, Ardia's Neutral.
    static func plainLit(appDark: Bool) -> Lit {
        let base = Roles.base(dark: appDark)
        return Lit(dark: appDark, darkened: false, tint: plainTint(dark: appDark), sidebarDark: appDark, fill: base.tabSelected, ink: base.tabSelectedText,
                   hover: base.tabHover, borderTop: base.border.0, borderBottom: base.border.1,
                   shadow: base.shadow, shadowRadius: base.shadowRadius).withFolder()
    }

    /// The Neutral preset's `window_tint`.
    static func plainTint(dark: Bool) -> [RGBA] {
        (dark ? [[0x1F, 0x1B, 0x1A, 0xFF], [0x23, 0x1F, 0x1E, 0xFF]] : [[0xF0, 0xF0, 0xF0, 0xFF], [0xF6, 0xF5, 0xF5, 0xFF]])
            .map { RGBA(bytes: $0) }
    }

    /// A space's look as Ardia's: its gradient's colours and angle, or its
    /// one colour; nil with none.
    @MainActor static func themeLook(_ look: SpaceLook?, space: UUID?) -> ThemeLook? {
        let stops: [[Double]]
        var angle = 135.0
        switch look {
        case .gradient(let gradient)?:
            stops = gradient.colours.prefix(SpaceGradient.most).compactMap(rgb(hex:))
            angle = gradient.angle
        case .colour(let index)? where index > 0 && Spaces.colours.indices.contains(index):
            guard let c = NSColor(Spaces.colours[index]).usingColorSpace(.sRGB) else { return nil }
            stops = [[c.redComponent, c.greenComponent, c.blueComponent, 1]]
        default:
            return nil
        }
        guard !stops.isEmpty else { return nil }
        let glass = SpaceGlass.shared
        return ThemeLook(stops: stops, intensity: glass.intensity(space), translucency: glass.passThrough(space), angle: angle)
    }

    @MainActor static func lit(_ behind: Behind) -> Lit {
        let look = themeLook(behind.look, space: behind.space)
        let key = Worked(look: look, appDark: behind.appDark, surface: behind.surface)
        if let kept = worked.first(where: { $0.0 == key }) { return kept.1 }
        let lit = look.map { Self.lit($0, appDark: behind.appDark, surface: behind.surface) }
            ?? plainLit(appDark: behind.appDark, surface: behind.surface)
        worked.insert((key, lit), at: 0)
        if worked.count > 8 { worked.removeLast() }
        return lit
    }

    /// The last few sidebars worked out: every row, the column's ink, the
    /// glass and the hover card ask, each frame they are drawn.
    private struct Worked: Equatable {
        let look: ThemeLook?
        let appDark: Bool
        let surface: Surface
    }
    @MainActor private static var worked: [(Worked, Lit)] = []

    /// LOOK's sidebar on what it lies on.
    static func lit(_ look: ThemeLook, appDark: Bool, surface: Surface) -> Lit {
        switch surface {
        case .smoky:
            return lit(look, appDark: appDark)
        case .glass(let colour, _, _), .solid(let colour):
            // savannah's own glass, or no glass: the colour as much as it
            // lies there, over the glass's grey (with the desktop through
            // it, DesktopBehind) or the window's ground.
            let grey = surface.grey(dark: appDark)
            let tint = [look.area(0, 0), look.area(1, 1)].map { c in
                RGBA(unit: c.map { colour * ArdiaColour.clamp01($0) + (1 - colour) * grey })
            }
            return resolved(dark: appDark, darkened: false, tint: tint,
                            accent: RGBA(unit: look.shown(appDark: appDark).look.area(0.5, 0.5)))
        }
    }

    /// A space with no colour on what the sidebar lies on: Ardia's plain
    /// theme, its hover and light fill lifted until they show (savannah's:
    /// on a light plain sidebar Ardia's white all but vanished).
    static func plainLit(appDark: Bool, surface: Surface) -> Lit {
        var lit = plainLit(appDark: appDark)
        let g = surface.grey(dark: appDark, plain: true)
        let tint = [RGBA(unit: [g, g, g]), RGBA(unit: [g, g, g])]
        let ink: RGBA = appDark ? .white : .black
        lit.hover = visibleHover(lit.hover, ink: ink, tint)
        if !appDark { lit.fill = visible(lit.fill, fallback: .black, tint) }
        lit.quiet = quietInk(ink, tint)
        lit.tint = tint
        return lit.withFolder()
    }

    /// What the sidebar lies on.
    enum Surface: Equatable {
        /// Ardia's own glass (ArdiaGlass).
        case smoky
        /// savannah's other glass, the colour on it at this much; the
        /// desktop picture's grey, and the glass's Transparency, for how
        /// much of it shows through (DesktopBehind).
        case glass(colour: Double, desktop: Double? = nil, clear: Double = 0)
        /// No glass: the colour on the window's ground at this much.
        case solid(colour: Double)

        /// The grey under the colour: the glass's blur, as Ardia takes its
        /// own (`backdrop_under_grey` with no base), or the window's ground.
        func grey(dark: Bool, plain: Bool = false) -> Double {
            switch self {
            case .smoky: TabGlow.ThemeLook.underGrey(ArdiaGlass.plainBase(dark: dark), dark: dark)
            case .glass(_, let desktop, let clear):
                DesktopBehind.under(base: dark ? 0.16 : 0.92, desktop: desktop, clear: clear)
            case .solid: dark ? 0.11 : 1 // Palette.ground
            }
        }

        @MainActor static func of(_ browser: Browser, space: UUID?) -> Surface {
            let prefs = browser.prefs
            if browser.glassy {
                if ArdiaGlass.on(prefs, space: space) { return .smoky }
                let clear = SpaceGlass.shared.clear(space, prefs)
                return .glass(colour: ExactColour.tint(clear: clear),
                              desktop: DesktopBehind.grey(on: browser.window?.screen), clear: clear)
            }
            return .solid(colour: ExactColour.washAmount(browser))
        }
    }

    private static func rgb(hex: String) -> [Double]? {
        var text = hex.trimmingCharacters(in: .whitespaces)
        if text.hasPrefix("#") { text.removeFirst() }
        guard text.count == 6, let value = UInt32(text, radix: 16) else { return nil }
        return [Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255, Double(value & 0xFF) / 255, 1]
    }

    // MARK: - Ardia's selection and ink

    static func backdropOver(_ fill: RGBA, _ backdrop: RGBA) -> RGBA { fill.over(backdrop.opaque).quantized }

    static func ink(on rows: [RGBA], dark: Bool, floor: Swift.Float) -> RGBA {
        let (own, other) = dark ? (RGBA.white, RGBA.black) : (RGBA.black, RGBA.white)
        func worst(_ text: RGBA) -> Swift.Float { rows.map { text.contrast($0) }.reduce(.infinity, min) }
        let mine = worst(own)
        return mine >= floor || worst(other) <= mine ? own : other
    }

    static func lightnessDelta(_ fill: RGBA, _ backdrops: [RGBA]) -> Swift.Float {
        backdrops.map { abs(backdropOver(fill, $0).lightness - $0.opaque.lightness) }.reduce(.infinity, min)
    }

    /// Ardia's `overlay_at`: the colour at STEP hundredths, to the byte.
    static func overlay(_ c: RGBA, step: Int) -> RGBA {
        var bytes = c.bytes
        bytes[3] = UInt8(min(max((Double(step) * 2.55).rounded(), 0), 255))
        return RGBA(bytes: bytes)
    }

    /// Ardia's `visible_selection` (`lifted`, capped at a half).
    static func visible(_ fill: RGBA, fallback: RGBA, _ backdrops: [RGBA]) -> RGBA {
        func passes(_ c: RGBA) -> Bool { lightnessDelta(c, backdrops) >= minSelectionLightness }
        if backdrops.isEmpty || passes(fill) { return fill }
        let steps = Int((Double(maxFallbackAlpha) * 100).rounded())
        for step in 1...steps where passes(overlay(fallback, step: step)) { return overlay(fallback, step: step) }
        return overlay(fallback, step: steps)
    }

    /// What the column's rows need to work their light out: the space's
    /// look and which space, its Intensity and Pass-through blur with it,
    /// and whether the app is dark (Ardia's app_dark, whatever ink the
    /// column's rows were given).
    struct Behind: Equatable {
        var look: SpaceLook?
        var space: UUID?
        var appDark = true
        var surface: Surface = .smoky
    }
}

/// Ardia's f64 colour maths (color.rs, profile_theme.rs `arc_area`).
enum ArdiaColour {
    static func clamp01(_ v: Double) -> Double { v.isNaN ? 0 : min(max(v, 0), 1) }

    static func decode(_ v: Double) -> Double {
        let a = abs(v)
        let linear = a <= 0.04045 ? a / 12.92 : pow((a + 0.055) / 1.055, 2.4)
        return v.sign == .minus ? -linear : linear
    }

    static func encode(_ v: Double) -> Double {
        let a = abs(v)
        let gamma = a <= 0.0031308 ? a * 12.92 : 1.055 * pow(a, 1 / 2.4) - 0.055
        return v.sign == .minus ? -gamma : gamma
    }

    static func oklab(_ c: [Double]) -> [Double] {
        let (r, g, b) = (decode(c[0]), decode(c[1]), decode(c[2]))
        let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b)
        let m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b)
        let s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
        return [0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s]
    }

    static func fromOklab(_ lab: [Double]) -> [Double] {
        func cube(_ v: Double) -> Double { v * v * v } // Rust's powi(3)
        let l = cube(lab[0] + 0.3963377774 * lab[1] + 0.2158037573 * lab[2])
        let m = cube(lab[0] - 0.1055613458 * lab[1] - 0.0638541728 * lab[2])
        let s = cube(lab[0] - 0.0894841775 * lab[1] - 1.291485548 * lab[2])
        return [encode(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s),
                encode(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                encode(-0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s)]
    }

    static func mixOklab(_ a: [Double], _ b: [Double], _ t: Double) -> [Double] {
        let (la, lb) = (oklab(a), oklab(b))
        return fromOklab([la[0] + (lb[0] - la[0]) * t, la[1] + (lb[1] - la[1]) * t, la[2] + (lb[2] - la[2]) * t])
    }

    static func unitRelativeLuminance(_ c: [Double]) -> Double {
        0.2126 * decode(min(max(c[0], 0), 1)) + 0.7152 * decode(min(max(c[1], 0), 1)) + 0.0722 * decode(min(max(c[2], 0), 1))
    }

    private static func direction(_ degrees: Double) -> (Double, Double) {
        let r = degrees * .pi / 180
        return (sin(r), -cos(r))
    }

    private static func baseHalf(_ w: Double, _ h: Double, _ dx: Double, _ dy: Double) -> Double {
        (hypot(w * dx, h * dy) * hypot(w, h)) / (2 * max(w, h))
    }

    private static func overlayHalf(_ w: Double, _ h: Double, _ dx: Double, _ dy: Double) -> Double {
        (w * abs(dx) + h * abs(dy)) / 2
    }

    private static func along(_ degrees: Double, _ x: Double, _ y: Double, _ w: Double, _ h: Double,
                              _ half: (Double, Double, Double, Double) -> Double) -> Double {
        let (dx, dy) = direction(degrees)
        let hh = half(w, h, dx, dy)
        if hh <= 0 { return 0.5 }
        return ((x - w / 2) * dx + (y - h / 2) * dy) / (2 * hh) + 0.5
    }

    static func arcArea(_ colors: [[Double]], angle: Double, x: Double, y: Double, width: Double, height: Double) -> [Double] {
        guard let first = colors.first else { return [0.5, 0.5, 0.5] }
        let second = colors.count > 1 ? colors[1] : first
        let t = clamp01(along(angle, x, y, width, height, baseHalf) / TabGlow.ThemeLook.baseReach)
        let base = mixOklab(Array(first.prefix(3)), Array(second.prefix(3)), t)
        guard colors.count > 2 else { return base }
        let third = colors[2]
        let a = clamp01(along(angle + 45, x, y, width, height, overlayHalf)) * third[3]
        return [base[0] + (third[0] - base[0]) * a, base[1] + (third[1] - base[1]) * a, base[2] + (third[2] - base[2]) * a]
    }
}

extension TabGlow {
    /// Hands the window's views the space behind the column's rows. While a
    /// swipe goes between spaces, the space more than half in: the sidebar's
    /// ink turns with the colour that is mostly there, not after landing.
    struct Surroundings: ViewModifier {
        let look: SpaceLook?
        let space: UUID?
        let appDark: Bool
        let surface: (UUID?) -> Surface
        @ObservedObject var mix: WashMix

        func body(content: Content) -> some View {
            content.environment(\.tabGlowBehind, behind)
        }

        private var behind: Behind {
            guard let now = mix.now else { return Behind(look: look, space: space, appDark: appDark, surface: surface(space)) }
            let toward = now.amount >= 0.5
            let there = toward ? now.towardSpace : now.fromSpace
            return Behind(look: toward ? now.toward : now.from, space: there, appDark: appDark, surface: surface(there))
        }
    }
}

extension EnvironmentValues {
    /// The space behind the column's rows, for the lit tab's colours (TabGlow).
    @Entry var tabGlowBehind = TabGlow.Behind()
}
