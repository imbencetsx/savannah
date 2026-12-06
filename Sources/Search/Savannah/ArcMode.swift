import AppKit
import SwiftUI

// [savannah] Arc mode (Settings › Window › Arc mode): the window drawn the
// way Arc, Zen and Dia draw theirs. Search's own layout already has their
// shape (the tabs in a column, pinned squares over them, the page as a card);
// Arc mode is the finish on it.
//
// Turned on, it lays the tabs in a column on the left with the page as a
// card, and keeps what was there before for when it is turned off. While it
// is on:
// - a space with no colour of its own is washed with a soft gradient, as
//   Arc's and Zen's windows always are (`wash`);
// - the tab you're on is a light row raised off the column, the pinned
//   squares are tiles of their own on it, as Arc's Favorites and Zen's
//   Essentials are (`greys`);
// - the rows are roomier and the pinned tiles taller (`size`, through
//   Sidebar sizing's defaults: sizes chosen in Sidebar sizing still win);
// - the page is a softer card, rounder and lifted off the window with a
//   shadow, as Dia's and Arc's are (`cardRadius`, `softCard`).
// With Liquid Glass on (Tabs › Liquid Glass) the rows and tiles are Search's
// glass, and the window's dark glass keeps its own greys: Arc mode doesn't
// paint over either.
//
// Hooks in Search's files, each marked: Greys.chrome (Design.swift),
// Browser.wash (Spaces.swift), the page's card (App.swift), the stored
// switch (Prefs.swift).
enum ArcMode {
    static let key = "look.arc"
    /// What turning it on changed, to put back when it is turned off.
    static let beforeKey = "look.arc.before"

    // MARK: - the window's wash

    /// The gradient a space with no colour of its own is washed with.
    /// Toned as any space's gradient is (SpaceGradient), so it stays as
    /// faint as a space's own colour would be, light or dark.
    static let gradient = SpaceGradient(colours: ["#7FA2F7", "#C79BF2"], angle: 135)

    /// The wash when a space has none of its own: Arc mode's gradient, or
    /// Search's answer (none) with Arc mode off.
    @MainActor static func wash(_ prefs: Preferences) -> SpaceLook? {
        prefs.arcMode ? .gradient(gradient) : nil
    }

    /// How strongly Arc mode's own gradient is laid on: Rich, so the window
    /// is in colour as Arc's is. A space's own colour keeps its own
    /// strength; nil for Search's answer.
    @MainActor static func strength(_ browser: Browser) -> SpaceStrength? {
        guard browser.prefs.arcMode, let wash = browser.wash, wash == .gradient(gradient),
              !browser.showsSpaces || browser.washSpace.look == nil else { return nil }
        return .rich
    }

    // MARK: - the column's greys

    /// The column's greys while Arc mode is on: the live row and the
    /// pinned tiles lighter than the window under them, raised off it,
    /// rather than darker. Only on the window's ground beside the card,
    /// where they show; on a white ground (a panel, the strip) and under
    /// the window's dark Liquid Glass, Search's own.
    @MainActor static func greys(_ prefs: Preferences, onFrame: Bool) -> Greys? {
        guard prefs.arcMode, onFrame else { return nil }
        return arcGreys
    }

    static let arcGreys = Greys(
        wash: tone(light: 0.84, dark: 0.135), hover: tone(light: 0.42, dark: 0.065),
        tile: tone(light: 0.5, dark: 0.075), pinLive: tone(light: 0.96, dark: 0.17),
        markLive: tone(light: 0.84, dark: 0.135),
        washOnTile: Greys.frame.washOnTile, hoverOnTile: Greys.frame.hoverOnTile,
        muted: Greys.frame.muted, faint: Greys.frame.faint, controlInk: Palette.muted)

    /// White at one strength in a light window and another in a dark one.
    private static func tone(light: CGFloat, dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(white: 1, alpha: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }

    // MARK: - sizes

    /// Arc mode's size for one of the column's measures, roomier than
    /// Search's; nil for Search's own.
    static func size(_ measure: SidebarMeasure, roomy: Bool) -> CGFloat? {
        switch measure {
        case .tabHeight, .addressHeight: return roomy ? 38 : 34
        case .tabText: return roomy ? 14 : 13
        case .tabIcon, .pinnedTabIcon: return roomy ? 17 : 16
        case .pinHeight: return roomy ? 50 : 44
        case .tabSpacing: return 3
        default: return nil
        }
    }

    // MARK: - the page's card

    /// The card's corners while Arc mode is on.
    static let cardRadius: CGFloat = 12

    /// The card's corners: Arc mode's, or Search's.
    @MainActor static func cardRadius(_ prefs: Preferences, search: CGFloat) -> CGFloat {
        prefs.arcMode && search > 0 ? cardRadius : search
    }

    /// Whether the window's card is the soft one, with a shadow, rather
    /// than Search's crisp edge on whole pixels.
    @MainActor static func softCard(_ prefs: Preferences) -> Bool { prefs.arcMode }
}

// MARK: - on and off

extension Preferences {
    /// Turns Arc mode on or off. On, the tabs go into a column on the left
    /// and the page onto a card, as Arc has them; what that changed is kept,
    /// and put back when it is turned off, unless it was changed since.
    func setArcMode(_ on: Bool) {
        guard on != arcMode else { return }
        if on {
            var before: [String: Any] = [:]
            if tabsLayout != .left {
                before["layout"] = tabsLayout.rawValue
                tabsLayout = .left
            }
            if !cards {
                before["cards"] = false
                cards = true
            }
            Store.settings.set(before, forKey: ArcMode.beforeKey)
            arcMode = true
        } else {
            arcMode = false
            let before = Store.settings.dictionary(forKey: ArcMode.beforeKey) ?? [:]
            // Only what is still as Arc mode left it goes back.
            if let raw = before["layout"] as? String, let layout = TabsLayout(rawValue: raw), tabsLayout == .left {
                tabsLayout = layout
            }
            if before["cards"] as? Bool == false, cards { cards = false }
            Store.settings.removeObject(forKey: ArcMode.beforeKey)
        }
    }
}
