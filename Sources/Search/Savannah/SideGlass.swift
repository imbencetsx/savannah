import AppKit
import SwiftUI

// Liquid Glass sidebar (Settings › Appearance › Tabs, savannah): everything
// in the column that stood on a grey stands on the Mac's own Liquid Glass
// instead, SwiftUI's `glassEffect`. The address bar and each pinned square
// are the same clear glass, a pinned square you're not on with its mark
// quieter; the pinned square you're on, and the tab you're on under a pane
// that glides from tab to tab, are the regular glass: more there, with only
// a breath of white; the pinned square you're on is tinted with its own
// favicon's colour, so the favourite you're on stands out at a glance. The
// marks stay at full strength. The panes answer the pointer (`interactive`),
// as the Mac's own glass controls do.
//
// Off unless turned on; it counts only while the window is Liquid Glass,
// with titles in the column. Off, everything is as Search draws it.

enum SideGlass {
    static let key = "sidebar.glass"

    /// Whether the column's panes are glass now.
    @MainActor static func on(_ prefs: Preferences) -> Bool {
        prefs.sideGlass && available(prefs)
    }

    /// Whether the setting can count: Liquid Glass on the window, titles in
    /// the column.
    @MainActor static func available(_ prefs: Preferences) -> Bool {
        LiquidTab.available && prefs.glass && prefs.glassStyle.usesLiquidGlass && prefs.sidebar && !prefs.sideIcons
    }

    /// Use the same midpoint hue as the address glow. Keep some colour
    /// even when the sidebar is shaded almost black or white. A grey space,
    /// or one with no colour, gets a plain white: the Mac's accent, blue,
    /// stood out on its grey glass as a colour the space doesn't have.
    static let neutralAccent = Color(white: 0.78)

    static func hoverAccent(_ look: SpaceLook?) -> Color {
        guard var lab = ExactColour.lab(of: look), lab.chroma > 0.015 else {
            return neutralAccent
        }
        let scale = max(1, 0.12 / lab.chroma)
        lab.a *= scale
        lab.b *= scale
        lab.L = min(0.74, max(0.56, lab.L))
        return SpaceColourPicker.colour(lab)
    }

    /// What a pane is, for how much it shows.
    enum Role {
        /// The address bar.
        case address
        /// A pinned square at rest, under the pointer, and the one you're on.
        case pin, pinHovered, pinLive
        /// The selected row and the one under the pointer.
        case liveTab, hoveredTab
    }

    /// Whether a pane is the Mac's clear glass, or its regular glass, which
    /// has more body. The address bar and every pinned square you're not on
    /// are the same clear glass; the pinned square and the tab you're on are
    /// the regular glass: more there, with a breath of white (`white`), or
    /// the pinned square's favicon colour (`FaviconTint`).
    static func clear(_ role: Role) -> Bool {
        switch role {
        case .address, .pin, .pinHovered, .hoveredTab: return true
        case .pinLive, .liveTab: return false
        }
    }

    /// The white what you're on is tinted with, the glass's own tint: a
    /// breath, so it reads as chosen without turning white.
    static func white(_ role: Role, dark: Bool) -> Double {
        clear(role) ? 0 : (dark ? 0.08 : 0.06) * tintAmount / standardTint
    }

    // Ardia's Glass tint: how much tint lies on the sidebar's panes of
    // glass, 0 for none, 80 % as it comes.
    nonisolated static let tintKey = "sidebar.glass.tintAmount"
    static let standardTint = 0.8

    static var tintAmount: Double {
        get { (Store.settings.object(forKey: tintKey) as? Double).map { min(1, max(0, $0)) } ?? standardTint }
        set { Store.settings.set(min(1, max(0, newValue)), forKey: tintKey) }
    }


    /// How strongly the pinned square you're on takes its favicon's colour:
    /// slightly, so it is still glass, but enough to see at a glance.
    static func favicon(dark: Bool) -> Double { dark ? 0.2 : 0.16 }

    /// The glass's tint for what you're on: the favicon's colour for a pinned
    /// square with one, a breath of white otherwise.
    static func tint(_ role: Role, favicon colour: Color?, dark: Bool) -> Color {
        if !clear(role), let colour { return colour.opacity(favicon(dark: dark) * tintAmount / standardTint) }
        return .white.opacity(white(role, dark: dark))
    }
}

extension EnvironmentValues {
    /// Whether the column's panes are glass (SideGlass).
    @Entry var sideGlass = false
    @Entry var hoverAccent = Color(nsColor: .controlAccentColor)
    @Entry var sideGlassOpacity = SpaceGlass.defaultControlOpacity
    /// The tab you're on, for the gliding pane to take its favicon's colour
    /// when it is a pinned square (SideGlassLens).
    @Entry var sideGlassTab: Tab? = nil
}

struct SideGlassOpacity: ViewModifier {
    let space: UUID
    @ObservedObject private var settings = SpaceGlass.shared

    func body(content: Content) -> some View {
        content.environment(\.sideGlassOpacity, settings.controlOpacity(space))
    }
}

/// A pane of the Mac's Liquid Glass: clear or regular, as its role takes.
private struct SideGlassEffect<S: Shape>: ViewModifier {
    let role: SideGlass.Role
    let shape: S
    var interactive = true
    var favicon: Color? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.sideGlassOpacity) private var opacity
    @Environment(\.hoverAccent) private var accent

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            let glass = material
            content.background {
                // Fade the entire native effect, including its rim and reflection.
                // A fill underneath would change the colour of the glass instead.
                Color.clear
                    .glassEffect(interactive ? glass.interactive() : glass, in: shape)
                    .opacity(opacity)
            }
        } else {
            content
        }
    }

    @available(macOS 26, *)
    private var material: Glass {
        if role == .hoveredTab || role == .pinHovered {
            return .clear.tint(accent.opacity(0.24))
        }
        if SideGlass.clear(role) { return .clear }
        return .regular.tint(SideGlass.tint(role, favicon: favicon, dark: scheme == .dark))
    }
}

extension View {
    /// This view on a pane of the Mac's Liquid Glass, in `shape`.
    func sideGlass<S: Shape>(_ role: SideGlass.Role, in shape: S, interactive: Bool = true, favicon: Color? = nil) -> some View {
        modifier(SideGlassEffect(role: role, shape: shape, interactive: interactive, favicon: favicon))
    }

    /// The ground of a pane of the column: Liquid Glass while SideGlass is
    /// on, Search's own otherwise.
    @ViewBuilder
    func sideGlassGround<Ground: View>(_ on: Bool, role: SideGlass.Role, corner: CGFloat,
                                       @ViewBuilder otherwise: () -> Ground) -> some View {
        if on {
            sideGlass(role, in: RoundedRectangle(cornerRadius: corner, style: .continuous))
        } else {
            background { otherwise() }
        }
    }
}

/// A pinned square's tile: nothing but the glass, under the square's mark.
struct SideGlassTile: View {
    let role: SideGlass.Role
    let corner: CGFloat
    /// The square's favicon, for the one you're on to take its colour.
    var icon: NSImage? = nil

    var body: some View {
        Color.clear
            .sideGlass(role, in: RoundedRectangle(cornerRadius: corner, style: .continuous), interactive: false,
                       favicon: role == .pinLive ? FaviconTint.colour(of: icon) : nil)
            .allowsHitTesting(false)
            .animation(Motion.quick, value: role)
    }
}

/// The tab you're on, under SwiftUI's Liquid Glass while SideGlass is on:
/// the gliding pane Liquid Glass tab lays (LiquidTab.swift), drawn by
/// SwiftUI, with the spring's clock lent by a view of its own.
struct SideGlassLens: View {
    let corner: CGFloat
    let motion: LensMotion?
    @Environment(\.sideGlassTab) private var tab

    var body: some View {
        if let tab {
            Tinted(corner: corner, motion: motion, tab: tab)
        } else {
            Pane(corner: corner, motion: motion, favicon: nil)
        }
    }

    /// Watches the tab you're on: its favicon coming in, or its pin.
    private struct Tinted: View {
        let corner: CGFloat
        let motion: LensMotion?
        @ObservedObject var tab: Tab

        var body: some View {
            Pane(corner: corner, motion: motion,
                 favicon: tab.pin != nil && !tab.listed ? FaviconTint.colour(of: tab.icon) : nil)
                .animation(Motion.quick, value: tab.id)
        }
    }

    private struct Pane: View {
        let corner: CGFloat
        let motion: LensMotion?
        let favicon: Color?

        var body: some View {
            Color.clear
                .background { LensClock(motion: motion) }
                .sideGlass(.liveTab, in: RoundedRectangle(cornerRadius: corner, style: .continuous), interactive: false,
                           favicon: favicon)
                .allowsHitTesting(false)
        }
    }
}

/// A favicon's own colour: the most vivid of its pixels, weighed by how
/// much of the icon they cover. Nil for a grey, black or white icon, or a
/// template, which have no colour to give.
@MainActor
enum FaviconTint {
    private static var known: [ObjectIdentifier: Color?] = [:]

    static func colour(of icon: NSImage?) -> Color? {
        guard let icon, !icon.isTemplate else { return nil }
        let key = ObjectIdentifier(icon)
        if let colour = known[key] { return colour }
        let colour = measure(icon).map { Color(nsColor: $0) }
        if known.count > 400 { known.removeAll() }
        known[key] = colour
        return colour
    }

    /// The icon drawn small, its pixels' colours summed by how saturated and
    /// how solid each is.
    static func measure(_ icon: NSImage) -> NSColor? {
        let side = 16
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                            samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: side * 4, bitsPerPixel: 32),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        icon.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
        NSGraphicsContext.restoreGraphicsState()
        guard let data = bitmap.bitmapData else { return nil }
        var red = 0.0, green = 0.0, blue = 0.0, weight = 0.0, solid = 0.0
        for index in 0..<(side * side) {
            let alpha = Double(data[index * 4 + 3]) / 255
            guard alpha > 0.2 else { continue }
            // Premultiplied: back to the colour itself.
            let r = Double(data[index * 4]) / 255 / alpha, g = Double(data[index * 4 + 1]) / 255 / alpha
            let b = Double(data[index * 4 + 2]) / 255 / alpha
            let high = max(r, g, b), low = min(r, g, b)
            let saturation = high > 0 ? (high - low) / high : 0
            solid += alpha
            let w = alpha * saturation * saturation * high
            red += r * w; green += g * w; blue += b * w; weight += w
        }
        // Too little colour across the icon: a grey, black or white mark.
        guard solid > 0, weight / solid > 0.04 else { return nil }
        let colour = NSColor(deviceRed: red / weight, green: green / weight, blue: blue / weight, alpha: 1)
        // Its hue, softened: a tint, not a paint.
        return NSColor(hue: colour.hueComponent, saturation: min(0.7, max(0.45, colour.saturationComponent)),
                       brightness: max(0.8, colour.brightnessComponent), alpha: 1)
    }
}

/// A view in the window for the lens's spring to take its clock from, as
/// the AppKit pane lends itself (LiquidPaneView.Glass).
private struct LensClock: NSViewRepresentable {
    let motion: LensMotion?

    func makeNSView(context: Context) -> Clock {
        let view = Clock()
        view.motion = motion
        return view
    }

    func updateNSView(_ view: Clock, context: Context) {
        view.motion = motion
    }

    final class Clock: NSView {
        weak var motion: LensMotion?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if window != nil { motion?.view = self }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}
