import AppKit
import SwiftUI
import WebKit

// The window as glass, as Arc and Zen have it: the ground the page's card
// and the column sit on lets what is behind the window through, blurred,
// under a tint and a grain. Only for whoever turns it on (Settings ›
// Appearance › Window › Glass); off, nothing here is drawn and the window
// is as opaque as it always was.
//
// In either layout. The glass is laid once, under everything, as the
// window's ground; the column and the bookmarks bar, which paint a ground
// of their own, leave it out while there is glass, and the page stays as
// opaque as it always is. Not in full screen, where there is nothing
// behind the window to see, and not for a folded column (see glassUnder),
// which is out over the page when it shows at all, where the desktop would
// show through the page.
// [savannah] The folded column can wear its own Liquid Glass pane over the
// page instead (foldedColumnGlass). // [savannah]
//
// The layers, bottom up: the Mac's own blur of what is behind the window,
// the tint and the grain. The tint is the space's own colour or gradient:
// the wash the column, the strip and the bars lay over a solid ground is
// far too faint to read on glass, so on glass they leave it out and the
// glass wears the colour instead, once, under all of them. Transparency
// takes the colour off, down to the glass alone; the blur is always whole.
// [savannah] With Liquid Glass, Transparency adjusts a neutral backing
// [savannah] begin
// beneath the space's colour instead; frosted, it runs on past Search's
// most colour to all but solid (GlassGround.tintOpacity).
// [savannah] end
// Transparency and Grain are chosen where the colour is, in the space's
// Colour… (see SpaceLookPicker), and hold for every space; with spaces off,
// where there is no Colour…, in Settings under Glass.

extension Browser {
    /// Whether this window is glass right now.
    var glassy: Bool { prefs.glass && !fullScreen }

    /// Whether the column lies on the glass, and so leaves out a ground of
    /// its own: not while it is folded, when it is out over the page
    /// whenever it shows, sliding out or back in included.
    var glassUnder: Bool { glassy && !folded }

    /// The column on its way off the glass with ⌘S, over the page that
    /// already has its room, sliding or fading: it brings the glass along,
    /// a pane of its own. Left to the window's, it had none while the page
    /// waited to be drawn, and the page, white, showed through it; folded,
    /// mid-slide, it took the opaque ground of a column out over the page,
    /// and snapped from glass to a flat colour (idea 1317). Frosted either
    /// way: Liquid Glass of its own would bend the page under it.
    var columnGlass: Bool { glassy && leavingOnGlass }

    // [savannah] begin: the folded column's own Liquid Glass
    /// The folded sidebar samples the page beneath it. Keep its material
    /// in place for the whole peek animation, including on the way back in.
    var foldedColumnGlass: Bool {
        glassy && prefs.sidebar && prefs.glassStyle.usesLiquidGlass && folded && !columnGlass
    }
    // [savannah] end

    /// Whether the column lays its own opaque ground and wash.
    var columnGround: Bool { !glassUnder && !columnGlass && !foldedColumnGlass } // [savannah]

    /// The column wearing the glass while it leaves, or back to what it
    /// wears at rest: at once, or `after` the slide.
    func leaveOnGlass(_ on: Bool, after delay: TimeInterval = 0) {
        leaveTicket += 1
        let ticket = leaveTicket
        let set = { [weak self] in
            guard let self, ticket == self.leaveTicket, self.leavingOnGlass != on else { return }
            var still = Transaction()
            still.disablesAnimations = true
            withTransaction(still) { self.leavingOnGlass = on }
        }
        if delay <= 0 { set() } else { DispatchQueue.main.asyncAfter(deadline: .now() + delay) { MainActor.assumeIsolated { set() } } }
    }

    /// Whether the window should be marked opaque to the window server.
    ///
    /// Glass windows are clear so the Mac's blur shows behind them. In native
    /// full screen (⌃⌘F) on a ProMotion (> 60 Hz) display, marking the window
    /// opaque lets WindowServer enter Fullscreen Direct Scanout with variable
    /// refresh rate, which freezes animations on macOS 26/27 until a floating
    /// overlay (such as a NotificationCenter banner) forces compositing back
    /// (#2002). Leaving `isOpaque` false in native full screen on > 60 Hz
    /// displays keeps WindowServer on the regular compositing path while
    /// keeping the solid ground colour and without enabling any glass blur.
    nonisolated static func prefersOpaqueBacking(glassy: Bool, fullScreen: Bool, maxRefreshRate: Int) -> Bool {
        guard !glassy else { return false }
        if fullScreen, maxRefreshRate > 60 { return false }
        return true
    }

    /// The window under the views: clear for glass, otherwise the colour of
    /// the ground, so a resize or a slide never shows another colour at the
    /// edge for a frame.
    func paintGround(_ window: NSWindow?, maxRefreshRate: Int? = nil) {
        guard let window else { return }
        let rate = maxRefreshRate ?? window.screen?.maximumFramesPerSecond ?? NSScreen.main?.maximumFramesPerSecond ?? 60
        let inFullScreen = fullScreen || window.styleMask.contains(.fullScreen)
        window.isOpaque = Self.prefersOpaqueBacking(glassy: glassy, fullScreen: inFullScreen, maxRefreshRate: rate)
        if glassy {
            window.backgroundColor = .clear
        } else {
            window.backgroundColor = asCards ? Palette.NS.frame : Palette.NS.ground
        }
    }
}

/// The glass the card and the column sit on, tinted with the space's
/// colour or gradient (its menu › Colour…), or the plain ground for a space
/// with none, as much as Transparency leaves, under the Grain.
struct GlassGround: View {
    @ObservedObject var prefs: Preferences
    let look: SpaceLook?
    /// The Mac's frosted blur whatever the style (see Browser.columnGlass).
    var frosted = false
    /// The folded sidebar's glass samples the page through its own rounded pane. // [savannah]
    var floatingCorner: CGFloat? // [savannah]
    /// The window's, for the colour to go with a swipe (WashMix.swift).
    @ObservedObject var mix = WashMix.still // [savannah] levels follow the same transition as the wash
    /// The space it lies under: its own Transparency and Grain (SpaceGlass). // [savannah]
    var space: UUID? = nil // [savannah]
    @ObservedObject private var spaceGlass = SpaceGlass.shared // [savannah]
    // [savannah] begin: use the displayed spaces' own levels during a swipe
    private var clear: Double {
        mix.now?.glassLevel { spaceGlass.clear($0, prefs) } ?? spaceGlass.clear(space, prefs)
    }
    private var grain: Double {
        mix.now?.glassLevel { spaceGlass.grain($0, prefs) } ?? spaceGlass.grain(space, prefs)
    }
    // [savannah] end
    @Environment(\.washStrength) private var strength
    @Environment(\.washRoom) private var room
    @Environment(\.colorScheme) private var scheme

    // [savannah] begin: Transparency's range (Search's mostTint was the
    // colour at nought, and its line was (1 - clear) * mostTint)
    /// The colour at the middle of Transparency, the default: half of what
    /// the clear half of the slider runs down from.
    static let mostTint = 0.31
    /// The colour at Transparency nought: all but solid, for a window you
    /// want to see through hardly at all (oasis).
    static let solidTint = 0.92

    /// How much of the colour lies on the glass. The clear half of the
    /// slider is as it always was, the default at its middle unchanged; the
    /// other half goes on from there to all but solid.
    static func tintOpacity(clear: Double, style: GlassStyle, strength: SpaceStrength = .subtle) -> Double {
        // Liquid Glass: the strength says how much of the colour shows, up
        // to all but the colour itself at Bold.
        if style.usesLiquidGlass {
            switch strength {
            case .subtle: return mostTint
            case .rich: return 0.46
            case .vivid: return 0.64
            case .bold: return 0.86
            }
        }
        let clear = min(1, max(0, clear))
        if clear >= 0.5 { return (1 - clear) * mostTint }
        let half = 0.5 * mostTint
        return half + (solidTint - half) * (0.5 - clear) / 0.5
    }
    /// Keep bright wallpaper from washing out the dark sidebar at full
    /// transparency. The backing changes independently of the space tint.
    private var backingOpacity: Double {
        let floating = floatingCorner != nil
        let minimum = scheme == .dark ? (floating ? 0.30 : 0.50) : 0.08
        return minimum + (Self.solidTint - minimum) * (1 - clear) // [savannah] the space's own
    }
    // [savannah] end

    /// Grain at one: past the gradient's faint grain, and no further than
    /// still reads as glass rather than as noise.
    static let mostGrain = 0.113

    var body: some View {
        if ArdiaGlass.on(prefs, space: space) { ardia } else { // [savannah] Ardia's own glass with its look on
        ZStack {
            // [savannah] begin: the backing, Transparency's range and Glass
            // tuning (Search: material, then the tint at (1 - clear) * mostTint)
            material
            if prefs.glassStyle.usesLiquidGlass, look == nil { // [savannah] no grey under a colour
                Palette.frame.opacity(backingOpacity)
            }
            // With a colour, the tuning tunes the glass under it, and the
            // colour lies on top as picked.
            if look != nil { tuning }
            WashCrossfade(mix: mix, look: look) { tint($0).opacity($1) } // [savannah] the same layer shape throughout the transition
            .opacity(look == nil ? Self.tintOpacity(clear: clear, style: prefs.glassStyle, strength: strength) : ExactColour.tint(clear: clear)) // [savannah] the colour as picked, as much as Transparency says
            if look == nil { tuning }
            // [savannah] end
            if grain > 0 { // [savannah] the space's own
                Image(nsImage: Grain.tile)
                    .resizable(resizingMode: .tile)
                    .opacity(grain * Self.mostGrain) // [savannah] the space's own
            }
        }
        .allowsHitTesting(false)
        .animation(Motion.quick, value: look)
        } // [savannah]
    } // [savannah] the body's end, after Ardia's glass or Search's

    // [savannah] begin
    /// The window's glass as Ardia draws its own (ArdiaGlass.swift): its
    /// material behind the window, a base of black (white), the space's
    /// colours as much as Intensity and Pass-through blur say, then grain.
    private var ardia: some View {
        // Dark or light as Ardia shows the space (ProfileTheme::shown): a
        // deep colour dark on a light Mac, a pale one taken down on a dark.
        let shown = TabGlow.lit(TabGlow.Behind(look: look, space: space, appDark: scheme == .dark))
        let dark = shown.dark
        let intensity = mix.now?.glassLevel { spaceGlass.intensity($0) } ?? spaceGlass.intensity(space)
        let pass = mix.now?.glassLevel { spaceGlass.passThrough($0) } ?? spaceGlass.passThrough(space)
        let base = look == nil ? ArdiaGlass.plainBase(dark: dark)
            : ArdiaGlass.baseAlpha(intensity: intensity, passThrough: pass, dark: dark)
        return ZStack {
            BehindWindow(holed: !frosted && floatingCorner == nil, material: ArdiaGlass.material(dark: dark),
                         appearance: dark ? .darkAqua : .aqua)
                .clipShape(RoundedRectangle(cornerRadius: floatingCorner ?? 0, style: .continuous))
            (dark ? Color.black : Color.white).opacity(base)
            if look != nil {
                WashCrossfade(mix: mix, look: look) { tint($0).opacity($1) }
                    .colorMultiply(Color(.sRGB, white: shown.darkened ? TabGlow.ThemeLook.darkenedKeep : 1)) // Ardia's `darkened`
                    .opacity(ArdiaGlass.colourAlpha(intensity: intensity, passThrough: pass))
            }
            if grain > 0 {
                Image(nsImage: Grain.tile).resizable(resizingMode: .tile).opacity(grain * Self.mostGrain)
            }
        }
        .animation(Motion.quick, value: look)
        .allowsHitTesting(false) // only to see
    } // ardia

    /// Glass tuning (experimental, GlassTune.swift): your colour, then
    /// lighter or darker, over the tint and under the grain.
    @ViewBuilder private var tuning: some View {
        let tune = spaceGlass.tune(space, prefs) // the space's own
        if tune.tintAmount > 0 {
            tune.tintColour.opacity(tune.tintAmount * GlassTune.mostTint)
        }
        if tune.brightness > 0 {
            Color.white.opacity(tune.brightness * GlassTune.mostLight)
        } else if tune.brightness < 0 {
            Color.black.opacity(-tune.brightness * GlassTune.mostDark)
        }
    }
    // [savannah] end

    @ViewBuilder private var material: some View {
        if !frosted, prefs.glassStyle == .liquid, #available(macOS 26, *) {
            LiquidGlass(tune: spaceGlass.tune(space, prefs), corner: floatingCorner ?? 0, // [savannah]
                        tint: floatingCorner.map { _ in NSColor.black.withAlphaComponent(scheme == .dark ? 0.18 : 0.07) }) // [savannah]
        } else {
            // The window's own ground leaves the page's card out of its blur
            // (GlassPanes); the column's, out over the page, doesn't.
            BehindWindow(holed: !frosted, tune: spaceGlass.tune(space, prefs)) // [savannah] the space's own
        }
    }

    /// The colour itself, at its full strength: Transparency says how much
    /// of it lies on the glass.
    /// Toned as the wash tones it (Subtle, Rich, Vivid or Bold), so a space keeps
    /// the hue it has without glass.
    @ViewBuilder private func tint(_ look: SpaceLook?) -> some View {
        let dark = scheme == .dark
        switch look {
        case .colour(let colour)? where Spaces.wash(colour, dark: dark) != nil:
            Spaces.colours[colour] // [savannah] exactly as picked (Search: Spaces.toned(colour, strength, dark: dark))
        case .gradient(let gradient)?:
            GeometryReader { geo in
                let ends = gradient.points(frame: geo.frame(in: .global), room: room)
                LinearGradient(stops: gradient.exactStops(), startPoint: ends.start, endPoint: ends.end) // [savannah] exactly as picked (Search: gradient.stops(strength: strength, dark: dark))
            }
            .id(gradient)
            .transition(.opacity)
        default:
            if !prefs.glassStyle.usesLiquidGlass { Palette.frame } // [savannah] Liquid Glass has its backing
        }
    }
}

/// A floating panel's ground (⌘L's and ⌘K's field and the list under it,
/// the ⌃Tab switcher): with the window on glass, a pane of the same glass,
/// Liquid or frosted as Settings › Glass › Style has it, over the page
/// rather than the desktop; otherwise the plain ground it always had.
struct PanelGround: View {
    /// The window is glass right now (Browser.glassy).
    let glassy: Bool
    let style: GlassStyle
    let cornerRadius: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if glassy {
            if style == .liquid, #available(macOS 26, *) {
                LiquidPanel(cornerRadius: cornerRadius)
            } else {
                FrostedPanel().clipShape(shape)
            }
        } else {
            shape.fill(Palette.ground)
        }
    }
}

/// Liquid Glass, rounded as the panel is, bending what lies under it.
@available(macOS 26, *)
private struct LiquidPanel: NSViewRepresentable {
    let cornerRadius: CGFloat

    func makeNSView(context: Context) -> NSGlassEffectView {
        let view = NSGlassEffectView()
        view.style = .regular
        view.cornerRadius = cornerRadius
        return view
    }

    func updateNSView(_ view: NSGlassEffectView, context: Context) {
        view.cornerRadius = cornerRadius
    }
}

/// The Mac's frosted blur of what is in the window under the panel.
private struct FrostedPanel: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .withinWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// What is behind the window, blurred by the Mac. Kept active when the
/// window isn't key, as Arc keeps it: glass that turned grey whenever
/// another app came forward would be a different window each time.
private struct BehindWindow: NSViewRepresentable {
    var holed = false
    // [savannah] begin: Glass tuning on each pane
    var tune = GlassTune.standard
    /// Another material for the panes, and the appearance it is drawn in:
    /// Ardia's glass (ArdiaGlass).
    var material: NSVisualEffectView.Material = .underWindowBackground
    var appearance: NSAppearance.Name?

    func makeNSView(context: Context) -> NSView {
        let view: NSView = holed ? GlassPanes() : GlassPanes.pane()
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: NSView, context: Context) {
        if let panes = view as? GlassPanes {
            panes.tune = tune
            panes.dress(material, appearance)
            panes.unsettle()
        } else if let pane = view as? TunedEffectView {
            pane.tune = tune
            GlassPanes.dress(pane, material, appearance)
        }
    }
    // [savannah] end
}

/// The window's glass, blurred everywhere but under the page.
///
/// The blur is the window server's: each time anything in its area is
/// drawn again, what is behind the window is read and blurred afresh. Laid
/// whole under the window, that was the whole page's area for every frame
/// a page scrolled or played, under a card that hides it all (reported:
/// glass with the page as a card lagged on an M1 MacBook Air, WindowServer
/// the top user of the GPU, and was smooth with both off). So the blur
/// is four panes around a hole under the page, the hole
/// well inside the page's opaque card (`inset` past its round corners), and
/// a page scrolling no longer touches the blur at all, short of the band at
/// the card's edge.
///
/// It looks the same: the hole is only ever where an opaque page covers
/// it. Whenever anything moves — the window resized, the column sliding,
/// the card closing in, a tab switched — the blur is whole again at once,
/// and the hole is cut again only once everything has stood still for a
/// moment, measured as Core Animation will draw it. No page in a single
/// stage (Split View, Search's own pages, a page that draws no ground of
/// its own, full screen) leaves the blur whole.
final class GlassPanes: NSView {
    /// Past the card's round corners (Metrics.cardRadius), and a little
    /// more for the hairline at its edge.
    static let inset: CGFloat = 16
    /// How long everything must stand still before the hole is cut.
    static let calm: TimeInterval = 0.3

    private let panes = (0..<4).map { _ in GlassPanes.pane() }
    // [savannah] begin: another material for the panes (ArdiaGlass)
    func dress(_ material: NSVisualEffectView.Material, _ appearance: NSAppearance.Name?) {
        for pane in panes { Self.dress(pane, material, appearance) }
    }

    static func dress(_ pane: NSVisualEffectView, _ material: NSVisualEffectView.Material, _ appearance: NSAppearance.Name?) {
        if pane.material != material { pane.material = material }
        if pane.appearance?.name != appearance { pane.appearance = appearance.flatMap(NSAppearance.init(named:)) }
    }
    // [savannah] end
    /// Glass tuning, for each pane (GlassTune.swift). // [savannah]
    var tune = GlassTune.standard { // [savannah]
        // [savannah] begin
        didSet { for pane in panes { pane.tune = tune } }
    }
        // [savannah] end
    private var settleTicket = 0
    // [savannah] begin: the page watched for a move (GlassFollows.swift)
    let follower = GlassFollower()
    private(set) static weak var stageShown: StageView?
    func pageHole() -> CGRect? {
        Self.opaquePage(in: window, under: self).map { $0.insetBy(dx: Self.inset, dy: Self.inset).intersection(bounds) }
    }
    // [savannah] end
    /// The hole, in this view's coordinates; nil while the blur is whole.
    private(set) var hole: CGRect?
    private static let all = NSHashTable<GlassPanes>.weakObjects()

    static func pane() -> TunedEffectView { // [savannah] Search: NSVisualEffectView
        let view = TunedEffectView() // [savannah]
        view.material = .underWindowBackground
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        for pane in panes { addSubview(pane) }
        Self.all.add(self)
        whole()
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    /// Something in the window moved: whole now, a hole once it is still.
    /// For the bench: each glass in the window, its hole and its panes.
    static func report(_ window: NSWindow?) -> [[String: Any]] {
        all.allObjects.filter { $0.window === window }.map { glass in
            let box = { (r: CGRect) in [r.minX, r.minY, r.width, r.height].map { Double($0) } }
            return ["bounds": box(glass.bounds), "hole": glass.hole.map(box) ?? [], "why": why,
                    // [savannah] begin
                    "panes": glass.panes.map { box($0.frame) },
                    // Glass tuning: each pane's backdrop, as it is drawn.
                    // [savannah] end
                    "tuned": glass.panes.map { GlassTuner.report($0) }] // [savannah]
        }
    }

    static func unsettle(_ window: NSWindow?) {
        for glass in all.allObjects where glass.window === window { glass.unsettle() }
    }

    func unsettle() {
        settleTicket += 1
        // Always whole: with no hole the one pane must still match the view's
        // size at each layout. Born at zero, the window had no blur until the
        // cut, 0.3 s on, after full screen and at launch (3 Dec 2026).
        whole()
        let ticket = settleTicket
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.calm) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, ticket == self.settleTicket else { return }
                self.cut()
            }
        }
    }

    override func layout() {
        super.layout()
        unsettle()
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        unsettle()
    }

    private func whole() {
        hole = nil
        panes[0].frame = bounds
        for pane in panes.dropFirst() { pane.frame = .zero }
    }

    private func cut() {
        guard let found = Self.opaquePage(in: window, under: self) else { whole(); return }
        let rect = found.insetBy(dx: Self.inset, dy: Self.inset).intersection(bounds)
        guard rect.width > 40, rect.height > 40 else { whole(); return }
        hole = rect
        // Top and bottom the whole width; left and right between them.
        panes[0].frame = CGRect(x: 0, y: 0, width: bounds.width, height: rect.minY)
        panes[1].frame = CGRect(x: 0, y: rect.maxY, width: bounds.width, height: bounds.height - rect.maxY)
        panes[2].frame = CGRect(x: 0, y: rect.minY, width: rect.minX, height: rect.height)
        panes[3].frame = CGRect(x: rect.maxX, y: rect.minY, width: bounds.width - rect.maxX, height: rect.height)
        followPage() // [savannah]
    }

    /// The page on show in the window's one stage, in `view`'s coordinates
    /// as Core Animation places it (the slide's offsets included), when it
    /// is there whole, opaque and drawing its own ground; nil otherwise.
    /// Why the last cut left the blur whole, for the bench.
    private(set) static var why = ""

    static func opaquePage(in window: NSWindow?, under view: NSView) -> CGRect? {
        why = "no window"
        guard let window, !window.styleMask.contains(.fullScreen), let content = window.contentView,
              let mine = view.layer else { return nil }
        // The window's stage holds a slot (a StageView) for each page on
        // show: one, unless two are side by side in Split View.
        var stages: [StageView] = []
        func walk(_ v: NSView) {
            if let stage = v as? StageView {
                if !stage.isHidden, stage.frame.width > 0, stage.frame.height > 0 { stages.append(stage) }
                return
            }
            for sub in v.subviews { walk(sub) }
        }
        walk(content)
        why = "\(stages.count) stages"
        guard stages.count == 1, let stage = stages.first, !stage.isHiddenOrHasHiddenAncestor,
              stage.layer?.mask == nil, let stageLayer = stage.layer else { return nil }
        why = "page"
        let pages = stage.subviews.compactMap { $0 as? WKWebView }.filter { !$0.isHidden && $0.alphaValue >= 1 }
        guard let page = pages.last, page.frame.contains(stage.bounds.insetBy(dx: 1, dy: 1)),
              page.value(forKey: "drawsBackground") as? Bool != false else { return nil }
        // Seen fully: nothing between it and the window faded.
        var layer: CALayer? = stageLayer
        while let at = layer {
            if at.opacity < 1 || at.isHidden { why = "faded \(type(of: at.delegate as Any))"; return nil }
            layer = at.superlayer
        }
        why = ""
        stageShown = stage // [savannah]
        return mine.convert(stageLayer.bounds, from: stageLayer)
    }
}

/// The glass's kind: the Mac's frosted blur, or Liquid Glass.
enum GlassStyle: String, CaseIterable, Identifiable {
    case frosted, liquid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .frosted: return "Frosted"
        case .liquid: return "Liquid"
        }
    }

    var usesLiquidGlass: Bool { self == .liquid && Self.liquidAvailable } // [savannah]

    /// Liquid Glass is the Mac's from macOS 26; before that there is only
    /// frosted, and the choice isn't offered.
    static var liquidAvailable: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }
}

/// Liquid Glass, macOS 26's: one pane of it under the whole window, square
/// at its edges, which the window's own corners round.
// [savannah] begin: or the folded column's, rounded, tinted and tuned
@available(macOS 26, *)
private struct LiquidGlass: NSViewRepresentable {
    var tune = GlassTune.standard
    var corner: CGFloat = 0
    var tint: NSColor?

    func makeNSView(context: Context) -> TunedGlassView {
        let view = TunedGlassView()
        view.style = .regular
        updateNSView(view, context: context)
        return view
    }

    func updateNSView(_ view: TunedGlassView, context: Context) {
        if view.cornerRadius != corner { view.cornerRadius = corner }
        if view.tintColor != tint { view.tintColor = tint }
        view.tune = tune
    }
    // [savannah] end
}
