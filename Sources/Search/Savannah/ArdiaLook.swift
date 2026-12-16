import AppKit
import SwiftUI

// Ardia's look on savannah's column: Ardia's glass (the desktop through it,
// blurred hard, toned down and smoky, as Ardia's sidebar is: its colours
// are the wallpaper's), its rows at Ardia's sizes (34 tall, 3 apart,
// 16-point icons, 41-point tiles), titles a little softer than the tab
// you're on and fading out at their end rather than cut with an ellipsis,
// and a press that springs back as Ardia's does.
//
// Turning it on the first time sets Glass tuning to the Ardia look and
// Sidebar sizing to Ardia's sizes; after that both are the person's to
// change in Settings, as any tuning is.
@MainActor
enum ArdiaLook {
    nonisolated static let key = "look.ardia"
    nonisolated static let appliedKey = "look.ardia.applied"

    /// Ardia's sizes for the column (Sidebar sizing's measures).
    static let sizes: [SidebarMeasure: Double] = [
        .tabHeight: 34, .tabSpacing: 3, .tabIcon: 16, .pinnedTabIcon: 16, .tabText: 13,
        .pinHeight: 41, .pinSpacing: 6, .inset: 9,
    ]

    /// How a title not in front is drawn beside the one that is.
    static let quietTitle = 0.78
    /// How long a title's fading end is.
    static let titleFade: CGFloat = 24

    static var wanted: Bool {
        get { Store.settings.object(forKey: key) as? Bool ?? true }
        set { Store.settings.set(newValue, forKey: key) }
    }

    private static var checked = false

    /// The first time the look is drawn, its glass and sizes go in once.
    static func settle(_ prefs: Preferences) {
        guard !checked else { return }
        checked = true
        guard wanted, !Store.testing, !Store.settings.bool(forKey: appliedKey) else { return }
        DispatchQueue.main.async { apply(prefs) }
    }

    /// Ardia's glass and sizes, whatever was there: on turning the look on.
    static func apply(_ prefs: Preferences) {
        Store.settings.set(true, forKey: appliedKey)
        if !prefs.glassTuning { prefs.glassTuning = true }
        prefs.glassTune = GlassLook.ardia.tune
        if !prefs.sidebarSizing { prefs.sidebarSizing = true }
        for (measure, value) in sizes { prefs.setSidebarSize(CGFloat(value), for: measure) }
    }

    // MARK: - rows

    /// A title's ink in the column: the tab in front in full, the rest a
    /// little softer, lit under the pointer. nil: Search's answer.
    static func ink(live: Bool, hovering: Bool, prefs: Preferences) -> Color? {
        settle(prefs)
        guard wanted, !NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast else { return nil }
        return live ? Palette.ink : Palette.ink.opacity(hovering ? 0.92 : quietTitle)
    }

    /// A title too long for its row fades out over its last 24 points
    /// instead of ending in an ellipsis.
    struct FadingTitle: ViewModifier {
        var on = true
        @State private var full: CGFloat = 0
        @State private var room: CGFloat = 0

        func body(content: Content) -> some View {
            if on, ArdiaLook.wanted {
                content
                    .fixedSize(horizontal: true, vertical: false)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { full = $0 }
                    .frame(minWidth: 0, maxWidth: full > 0 ? full : nil, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self, of: { $0.size.width }) { room = $0 }
                    .clipped()
                    .mask {
                        HStack(spacing: 0) {
                            Rectangle()
                            if full > room + 0.5 {
                                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(width: min(ArdiaLook.titleFade, room))
                            }
                        }
                    }
            } else {
                content
            }
        }
    }
}

// MARK: - Motion

/// Ardia's press: in at once with no bounce, out with a little give
/// (its hover_fill springs, response and damping as SwiftUI takes them).
@MainActor
enum ArdiaMotion {
    static var pressIn: Animation? { Motion.reduced ? nil : .spring(response: 0.12, dampingFraction: 1) }
    static var release: Animation? { Motion.reduced ? nil : .spring(response: 0.28, dampingFraction: 0.55) }

    /// A press's animation, in or out: Ardia's with its look on, nil for
    /// Search's answer.
    static func press(_ down: Bool) -> Animation?? {
        guard ArdiaLook.wanted else { return nil }
        return .some(down ? pressIn : release)
    }
}
