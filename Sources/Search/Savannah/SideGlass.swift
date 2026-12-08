import AppKit
import SwiftUI

// Liquid Glass sidebar (Settings › Appearance › Tabs, savannah): everything
// in the column that stood on a grey stands on the Mac's own Liquid Glass
// instead, SwiftUI's `glassEffect`. The address bar and each pinned square
// are the same clear glass, a pinned square you're not on with its mark
// quieter; the pinned square you're on, and the tab you're on under a pane
// that glides from tab to tab, are the regular glass: more there, with only
// a breath of white, the glass's own tint. The panes answer the pointer (`interactive`),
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

    /// What a pane is, for how much it shows.
    enum Role {
        /// The address bar.
        case address
        /// A pinned square at rest, under the pointer, and the one you're on.
        case pin, pinHovered, pinLive
        /// The tab you're on.
        case liveTab
    }

    /// Whether a pane is the Mac's clear glass, or its regular glass, which
    /// has more body. The address bar and every pinned square you're not on
    /// are the same clear glass; the pinned square and the tab you're on are
    /// the regular glass: more there, and only a breath of white (`white`).
    static func clear(_ role: Role) -> Bool {
        switch role {
        case .address, .pin, .pinHovered: return true
        case .pinLive, .liveTab: return false
        }
    }

    /// The white what you're on is tinted with, the glass's own tint: a
    /// breath, so it reads as chosen without turning white.
    static func white(_ role: Role, dark: Bool) -> Double {
        clear(role) ? 0 : (dark ? 0.08 : 0.06)
    }

    /// A pinned square you're not on, its mark quieter, as an inactive
    /// control's is: back to full under the pointer.
    struct Resting: ViewModifier {
        let on: Bool

        func body(content: Content) -> some View {
            content
                .opacity(on ? 0.55 : 1)
                .saturation(on ? 0.35 : 1)
                .animation(Motion.quick, value: on)
        }
    }
}

extension EnvironmentValues {
    /// Whether the column's panes are glass (SideGlass).
    @Entry var sideGlass = false
}

/// A pane of the Mac's Liquid Glass: clear or regular, as its role takes.
private struct SideGlassEffect<S: Shape>: ViewModifier {
    let role: SideGlass.Role
    let shape: S
    var interactive = true
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if #available(macOS 26, *) {
            let glass = SideGlass.clear(role) ? Glass.clear
                : Glass.regular.tint(.white.opacity(SideGlass.white(role, dark: scheme == .dark)))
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
