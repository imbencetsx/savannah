import AppKit
import SwiftUI

// Liquid Glass sidebar (Settings › Appearance › Tabs, savannah): everything
// in the column that stood on a grey stands on the Mac's own Liquid Glass
// instead, SwiftUI's `glassEffect`, its clear glass. The address bar is a
// pane of glass; each pinned square is a tile of glass of its own, see-through
// until it is chosen; the tab you're on is under a pane of glass that glides
// from tab to tab. Each takes only the grey it had before as its tint, so
// nothing is brighter than it was; and the panes answer the pointer
// (`interactive`), as the Mac's own glass controls do.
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

    /// What a pane is, for how much it shows.
    enum Role {
        /// The address bar.
        case address
        /// A pinned square at rest, under the pointer, and the one you're on.
        case pin, pinHovered, pinLive
        /// The tab you're on.
        case liveTab
    }

    /// Which of the column's old greys a pane's glass is tinted with. Every
    /// pane is the Mac's clear glass, the most see-through: a pinned square
    /// you're not on is that glass alone, and what is chosen or under the
    /// pointer takes the grey it had before, and no more, so nothing in the
    /// column is brighter than it was without the glass.
    static func tint(_ role: Role) -> KeyPath<Greys, Color>? {
        switch role {
        case .address: return \.hover
        case .pin: return nil
        case .pinHovered: return \.tileHover
        case .pinLive: return \.pinLive
        case .liveTab: return \.wash
        }
    }
}

extension EnvironmentValues {
    /// Whether the column's panes are glass (SideGlass).
    @Entry var sideGlass = false
}

/// A pane of the Mac's Liquid Glass, tinted with the light its role takes.
private struct SideGlassEffect<S: Shape>: ViewModifier {
    let role: SideGlass.Role
    let shape: S
    var interactive = true
    @Environment(\.greys) private var greys

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            let glass = SideGlass.tint(role).map { Glass.clear.tint(greys[keyPath: $0]) } ?? Glass.clear
            content.glassEffect(interactive ? glass.interactive() : glass, in: shape)
        } else {
            content
        }
    }
}

extension View {
    /// This view on a pane of the Mac's Liquid Glass, in `shape`.
    func sideGlass<S: Shape>(_ role: SideGlass.Role, in shape: S, interactive: Bool = true) -> some View {
        modifier(SideGlassEffect(role: role, shape: shape, interactive: interactive))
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

    var body: some View {
        Color.clear
            .sideGlass(role, in: RoundedRectangle(cornerRadius: corner, style: .continuous), interactive: false)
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

    var body: some View {
        Color.clear
            .background { LensClock(motion: motion) }
            .sideGlass(.liveTab, in: RoundedRectangle(cornerRadius: corner, style: .continuous), interactive: false)
            .allowsHitTesting(false)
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
