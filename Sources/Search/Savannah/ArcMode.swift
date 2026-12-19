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
// Browser.wash (Spaces.swift), the page's card (App.swift and CardEdge in
// Design.swift), the stage's cards (PaneStage.swift), the stored switch
// (Prefs.swift).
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

    /// The wash for one window: only a regular one. A private window keeps
    /// its own look, and a website's popup its plain one.
    @MainActor static func wash(in browser: Browser) -> SpaceLook? {
        browser.regularWindow ? wash(browser.prefs) : nil
    }

    /// How strongly Arc mode's own gradient is laid on: Rich, so the window
    /// is in colour as Arc's is. A space's own colour keeps its own
    /// strength; nil for Search's answer.
    @MainActor static func strength(_ browser: Browser) -> SpaceStrength? {
        guard browser.prefs.arcMode, browser.regularWindow, let wash = browser.wash, wash == .gradient(gradient),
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

    /// The column's greys in one window: Arc mode's only on the window's
    /// own ground, not over a Home background showing through the column,
    /// which has Search's, and not in a private window, which keeps its own
    /// look (its rows and the live row's edge too) as it keeps its colour.
    @MainActor static func greys(for browser: Browser, onFrame: Bool) -> Greys? {
        guard browser.regularWindow, !(browser.homeBehindChrome && !browser.folded) else { return nil }
        return greys(browser.prefs, onFrame: onFrame)
    }

    static let arcGreys = Greys(
        wash: tone(light: 0.84, dark: 0.135), hover: tone(light: 0.42, dark: 0.065),
        tile: tone(light: 0.5, dark: 0.075), pinLive: tone(light: 0.96, dark: 0.17),
        markLive: tone(light: 0.84, dark: 0.135),
        // The focused pane's row in Split View, on a tile: lighter again,
        // never darker than the tile under it.
        washOnTile: tone(light: 0.68, dark: 0.1), hoverOnTile: tone(light: 0.3, dark: 0.04),
        // Titles not in front, and New tab and the address's placeholder,
        // dark enough to read on the coloured ground: 4.5:1 on Arc mode's
        // own wash, and on a space's Vivid colour for the titles.
        // The address's buttons (Copy Address, Site Settings) 3:1 at least
        // on a Vivid colour's wash, as Search's grey was not.
        muted: ink(light: 0.62, dark: 0.5459), faint: ink(light: 0.56, dark: 0.52), controlInk: ink(light: 0.6, dark: 0.55))

    /// Whether these are Arc mode's raised greys, for what is drawn only on
    /// them (the live row's edge, the dimmer parts of an address).
    static func raised(_ greys: Greys) -> Bool { greys.wash == arcGreys.wash }

    /// The ink of an address's dimmer parts (a subdomain, a port) on the
    /// column: Arc mode's muted on its greys, Search's elsewhere.
    static func dim(_ greys: Greys) -> Color { raised(greys) ? greys.muted : Palette.muted }

    /// Whether the tab you're on says its address at rest (Settings › Tabs ›
    /// Show the address on the tab you're on): with the address bar in
    /// sight, its title instead, whatever the look, since the bar says the
    /// address already; a page that isn't secure still says so
    /// (AtRest.said). Search's answer with no bar.
    @MainActor static func saysAddress(_ prefs: Preferences) -> Bool {
        prefs.showsAddress && !prefs.addressLine
    }

    /// Every row of pinned squares as wide as the fullest row's, the last
    /// row's spare places left empty at its end, so a square keeps its size
    /// from row to row as Favorites and Essentials do; nil for Search's,
    /// each row filling the column. No empty places kept beside a row
    /// alone, as Search keeps three: a place more as the column widened
    /// halved the squares with nothing new to show (`pinWidth` keeps them
    /// squares instead).
    @MainActor static func pinSlots(_ prefs: Preferences, rows: [Int], fits: Int) -> [Int]? {
        guard prefs.arcMode, let most = rows.max() else { return nil }
        return rows.map { _ in most }
    }

    /// A pinned square's width in a wide column: no wider than `widest`
    /// times its height in Arc mode, the room left over at the row's end,
    /// so widening the column never takes a place away and shrinks the
    /// rest. Search's width otherwise.
    @MainActor static func pinWidth(_ prefs: Preferences, _ width: CGFloat, square: CGFloat) -> CGFloat {
        prefs.arcMode ? min(width, square * widest) : width
    }

    /// The widest a pinned square is, against its height.
    static let widest: CGFloat = 2.4

    /// Black at one strength in a light window, white at another in a
    /// dark one: the column's text.
    private static func ink(light: CGFloat, dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                ? NSColor(white: 1, alpha: dark) : NSColor(white: 0, alpha: light)
        })
    }

    /// White at one strength in a light window and another in a dark one.
    private static func tone(light: CGFloat, dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            NSColor(white: 1, alpha: appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light)
        })
    }

    // MARK: - sizes

    /// Arc mode's size for one of the column's measures, roomier than
    /// Search's; nil for Search's own. The pinned squares are the taller
    /// ones only with Bigger pinned squares on too, as Search's are
    /// (SideBar.square).
    static func size(_ measure: SidebarMeasure, roomy: Bool, squares: Bool = true) -> CGFloat? {
        switch measure {
        case .tabHeight, .addressHeight: return roomy ? 38 : 34
        case .tabText: return roomy ? 14 : 13
        case .tabIcon, .pinnedTabIcon: return roomy ? 17 : 16
        case .pinHeight: return roomy && squares ? 50 : 44
        case .tabSpacing: return 3
        default: return nil
        }
    }

    // MARK: - the page's card

    /// The card's corners while Arc mode is on, at the least.
    static let cardRadius: CGFloat = 12

    /// The card's corners: Arc mode's, or Search's where those are rounder
    /// (since Search 1.0.26 they nest inside the window's, #2214).
    @MainActor static func cardRadius(_ prefs: Preferences, search: CGFloat) -> CGFloat {
        prefs.arcMode && search > 0 ? max(cardRadius, search) : search
    }

    /// Whether the window's card is the soft one, with a shadow, rather
    /// than Search's crisp edge on whole pixels.
    @MainActor static func softCard(_ prefs: Preferences) -> Bool { prefs.arcMode }

    /// The shadow under one of the stage's cards (PaneStage), as CardEdge
    /// lifts the window's: Arc mode's, or none, Search's.
    @MainActor static func lift(_ ground: CALayer, on card: Bool) {
        let lifted = card && softCard(Shared.prefs)
        ground.shadowColor = NSColor.black.cgColor
        ground.shadowOpacity = lifted ? Swift.Float(CardEdge.shadow) : 0
        ground.shadowRadius = 6
        // The stage is flipped: down is up its y.
        ground.shadowOffset = CGSize(width: 0, height: 1)
    }
}

/// The tab you're on lifted off the column with a fine edge, as Arc's and
/// Zen's are: on Arc mode's greys only, and not over glass, which is its
/// own edge.
struct ArcLiveEdge<Edge: InsettableShape>: View {
    @Environment(\.greys) private var greys
    @Environment(\.colorScheme) private var scheme
    let shape: Edge

    var body: some View {
        if ArcMode.raised(greys) {
            shape
                .strokeBorder(scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.06), lineWidth: 1)
                .allowsHitTesting(false)
        }
    }
}

extension ArcLiveEdge where Edge == RoundedRectangle {
    /// A row's edge: its rounded rectangle.
    init(radius: CGFloat) { self.init(shape: RoundedRectangle(cornerRadius: radius, style: .continuous)) }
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
                // The three keys the layout is made of, as Set Up Like Arc
                // keeps them: a top layout keeps a side and icons under it.
                before["sidebar"] = sidebar
                before["sideIcons"] = sideIcons
                before["sidePosition"] = sidePosition.rawValue
                // And whether ⌘S made the icons, which .left forgets
                // (sideIcons' didSet): kept so the edge still opens them.
                before["foldTurned"] = iconsTurnedByFold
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
            if tabsLayout == .left {
                if let shown = before["sidebar"] as? Bool, let icons = before["sideIcons"] as? Bool,
                   let raw = before["sidePosition"] as? String, let position = SidebarPosition(rawValue: raw) {
                    sidePosition = position
                    sideIcons = icons
                    sidebar = shown
                    if before["foldTurned"] as? Bool == true, icons, foldsToIcons { iconsTurnedByFold = true }
                } else if let raw = before["layout"] as? String, let layout = TabsLayout(rawValue: raw) {
                    tabsLayout = layout // kept by an earlier build
                }
            }
            if before["cards"] as? Bool == false, cards { cards = false }
            Store.settings.removeObject(forKey: ArcMode.beforeKey)
        }
    }
}
