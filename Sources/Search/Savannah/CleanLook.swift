import AppKit
import SwiftUI

// Clean look (Settings › Appearance, savannah): the sidebar drawn plainly and
// roomily, as the newest glass browsers draw theirs.
//
// - The lights set in from the corner, 25 in and 23.5 down, a toolbar's place,
//   with the sidebar's button beside them and back, forward and reload at the
//   far end, as chevrons.
// - Roomier sizes: an address bar 34 tall, pinned tiles 40, tab rows 33.
// - The site alone in the address bar, its buttons only under the pointer.
// - A dashed line between the pinned tiles and the tabs.
// - New Tab on top, with a menu of the other ways to open one, and to find
//   or tidy the tabs open.
// - The column on Liquid Glass (SideGlass), where the window is.
//
// Turning it on keeps what it changes, and turning it off puts back what is
// still as it left it, as Arc mode does (ArcMode.swift). Its sizes are
// Sidebar sizing's defaults while it is on: Sidebar sizing turned on again
// sets them from there.

enum CleanLook {
    static let key = "look.clean"
    /// What turning it on changed, to put back when it is turned off.
    static let beforeKey = "look.clean.before"
    /// The column's width while it is on.
    static let width: CGFloat = 248

    /// Whether the column is drawn the clean way now: on, with titles in the
    /// column.
    @MainActor static func on(_ prefs: Preferences) -> Bool {
        prefs.cleanLook && prefs.sidebar && !prefs.iconColumn
    }

    /// Its sizes, by Sidebar sizing's measures: the ones savannah's maker
    /// set by hand (20 Dec 2026), so the column is drawn at them with
    /// Sidebar sizing off. SavannahDefaults starts Sidebar sizing at them too.
    static let sizes: [String: Double] = [
        "inset": 9, "topBar": 47, "lightsLeft": 18, "lightsTop": 24,
        "navigationButton": 36, "navigationIcon": 13.5,
        "addressHeight": 35.5, "addressText": 13, "addressButton": 20,
        "tabHeight": 34, "tabText": 13, "tabIcon": 16, "pinnedTabIcon": 16, "tabSpacing": 3,
        "pinHeight": 44.5, "pinIcon": 15.5, "pinSpacing": 6,
    ]

    /// Its size for one of the column's measures; nil for Search's own.
    static func size(_ measure: SidebarMeasure) -> CGFloat? {
        sizes[measure.rawValue].map { CGFloat($0) }
    }

    /// Back and forward as chevrons, the way the Mac's own toolbars draw them;
    /// Savannah's arrows otherwise.
    static func door(back: Bool, clean: Bool) -> String {
        clean ? (back ? "chevron.left" : "chevron.right") : (back ? "arrow.left" : "arrow.right")
    }

    /// A door's symbol size and weight: Sidebar sizing's for back, forward,
    /// reload and the sidebar's button; otherwise larger and lighter in the
    /// clean look.
    static func doorFont(_ clean: Bool, size: CGFloat? = nil) -> Font {
        .system(size: size ?? (clean ? 15 : 11), weight: clean ? .regular : .medium)
    }

    /// A door's height: room round its symbol, never less than Search's 26.
    static func doorHeight(_ size: CGFloat?) -> CGFloat { max(26, (size ?? 0) + 12) }

    /// The address bar's buttons: in sight only under the pointer, or while
    /// what they open is out, in the clean look.
    struct Reveal: ViewModifier {
        let hidden: Bool

        func body(content: Content) -> some View {
            content
                .opacity(hidden ? 0 : 1)
                .animation(Motion.quick, value: hidden)
        }
    }
}

extension EnvironmentValues {
    /// Whether the column is drawn the clean way (CleanLook).
    @Entry var cleanLook = false
}

/// The line between the pinned tiles and the tabs, dashed.
struct CleanDashes: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { context, size in
            var line = Path()
            line.move(to: CGPoint(x: 0, y: size.height / 2))
            line.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(line, with: .color(scheme == .dark ? .white.opacity(0.16) : .black.opacity(0.14)),
                           style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .frame(height: 1)
        .accessibilityHidden(true)
    }
}

/// New Tab, on top of the tabs: a plus, its name, and a chevron at its end
/// with the other ways to open one, and to find or tidy the tabs open
/// (CleanNewTabMenu).
struct CleanNewTab: View {
    @Environment(\.greys) private var greys
    let browser: Browser
    @ObservedObject var prefs: Preferences
    let height: CGFloat
    let size: CGFloat

    @State private var hovering = false

    var body: some View {
        HStack(spacing: 0) {
            Button { browser.launch() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "plus")
                        .font(.system(size: 14, weight: .regular))
                        .frame(width: 16)
                    Text("New Tab")
                        .font(.system(size: size))
                    Spacer(minLength: 0)
                }
                .padding(.leading, 10)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .shortcutHelp("New Tab", "file.newTab")

            Button { openMenu() } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .regular))
                    .frame(width: 28, height: height)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("More Ways to Open a Tab")
            .padding(.trailing, 4)
        }
        .foregroundStyle(SidebarTabInk.colour(prefs, greys: greys, hovering: hovering))
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(hovering ? greys.hover : .clear)
        )
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
    }

    /// The menu under the chevron, its right edge at the chevron's
    /// (CleanNewTabMenu), found from the click: nothing measured meanwhile.
    private func openMenu() {
        guard let event = NSApp.currentEvent, let window = event.window else { return }
        let click = window.convertPoint(toScreen: event.locationInWindow)
        CleanNewTabMenu.pop(browser, under: NSPoint(x: click.x + 14, y: click.y - height / 2 - 4))
    }
}

/// Regular sidebar tabs and the New Tab row share the same foreground.
@MainActor
enum SidebarTabInk {
    static func colour(_ prefs: Preferences, greys: Greys, hovering: Bool, live: Bool = false) -> Color {
        if let ardia = ArdiaLook.ink(live: live, hovering: hovering, prefs: prefs) { return ardia }
        if live || prefs.highContrastText { return Palette.ink }
        return hovering ? Palette.ink.opacity(0.7) : greys.muted
    }
}

// MARK: - on and off

extension Preferences {
    /// Turns the clean look on or off. On, the tabs go into a column on the
    /// left if they weren't, and the column takes its width, the
    /// sidebar's button, New Tab on top and Liquid Glass, and Sidebar sizing
    /// steps aside so its sizes count; what that changed is kept, and put
    /// back when it is turned off, unless it was changed since.
    func setCleanLook(_ on: Bool) {
        guard on != cleanLook else { return }
        if on {
            var before: [String: Any] = [:]
            if tabsLayout != .left {
                // The layout's three keys, kept as Arc mode keeps them.
                before["sidebar"] = sidebar
                before["sideIcons"] = sideIcons
                before["sidePosition"] = sidePosition.rawValue
                before["foldTurned"] = iconsTurnedByFold
                tabsLayout = .left
            }
            before["sizing"] = sidebarSizing
            before["width"] = Double(sideWidth)
            before["foldButton"] = foldButton
            before["newTabPlace"] = newTabPlace.rawValue
            before["sideGlass"] = sideGlass
            Store.settings.set(before, forKey: CleanLook.beforeKey)
            sidebarSizing = false
            sideWidth = CleanLook.width
            foldButton = true
            newTabPlace = .top
            sideGlass = true
            cleanLook = true
        } else {
            cleanLook = false
            let before = Store.settings.dictionary(forKey: CleanLook.beforeKey) ?? [:]
            // Only what is still as the clean look left it goes back.
            if tabsLayout == .left, let shown = before["sidebar"] as? Bool, let icons = before["sideIcons"] as? Bool,
               let raw = before["sidePosition"] as? String, let position = SidebarPosition(rawValue: raw) {
                sidePosition = position
                sideIcons = icons
                sidebar = shown
                if before["foldTurned"] as? Bool == true, icons, foldsToIcons { iconsTurnedByFold = true }
            }
            if let sizing = before["sizing"] as? Bool, !sidebarSizing { sidebarSizing = sizing }
            if let width = before["width"] as? Double, sideWidth == CleanLook.width { sideWidth = CGFloat(width) }
            if let fold = before["foldButton"] as? Bool, foldButton { foldButton = fold }
            if let raw = before["newTabPlace"] as? String, let place = NewTabPlace(rawValue: raw), newTabPlace == .top {
                newTabPlace = place
            }
            if let glass = before["sideGlass"] as? Bool, sideGlass { sideGlass = glass }
            Store.settings.removeObject(forKey: CleanLook.beforeKey)
        }
    }
}

/// The column to the window's other side, from its right-click menu: the
/// same as Settings › Appearance › Tabs, Left or Right.
@MainActor
enum SidebarSide {
    /// The menu's line, or nil while the tabs aren't in a column of titles.
    static func title(_ prefs: Preferences) -> String? {
        switch prefs.tabsLayout {
        case .left: return "Move Sidebar to the Right"
        case .right: return "Move Sidebar to the Left"
        case .top, .icons: return nil
        }
    }

    static func flip(_ prefs: Preferences) {
        withAnimation(Motion.glide) {
            prefs.tabsLayout = prefs.tabsLayout == .right ? .left : .right
        }
    }
}
