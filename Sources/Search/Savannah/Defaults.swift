import Foundation

// [savannah] Where savannah starts from somewhere else than Search does.
// Each is a choice a person can still change in Settings; a choice already
// made stands. Search's own code reads these where it sets the default.
enum SavannahDefaults {
    /// A link from another app opens as a full tab of the window you used
    /// last, in the space it shows, not in a small window of its own
    /// (Preferences.settleLittleLinks), new install or old.
    static let linksAsTabs = true
    /// Closing the last tab goes to a pin, or leaves the window empty, not
    /// to a tab called New tab (Preferences.newTabAfterLast).
    static let pinAfterLastTab = true

    /// Registered over Search's defaults as Preferences starts, before it
    /// reads a line (and after a new install is told from an old one, so
    /// none of SyncDefault's or SidebarDefault's traces are among them).
    /// A test world starts from Search's defaults, none of these, as
    /// Search's own tests expect (as SidebarDefault.fresh does): the address
    /// bar in the column put every row its height lower than the rows its
    /// tests press on.
    static func registered(testing: Bool) -> [String: Any] {
        testing ? [:] : always.merging(look) { _, new in new }
    }

    /// On until turned off: the address bar in the column, with its panel
    /// (SiteHub), ⌘T's field floating over the page (OasisOmnibox), and the
    /// bar's field opened over the bar, as Zen's (FloatingAddress).
    /// The downloads button always at the column's foot, by the page, with
    /// the newest files on its card (RecentDownloads).
    static let always: [String: Any] = ["address.shown": true, "newtab.floating": true, FloatingAddress.key: true,
                                        "downloads.button": true, "downloads.open": DownloadsOpening.recent.rawValue]

    /// savannah's look and ways: the setup savannah's maker uses (20 Dec
    /// 2026), set as everyone's starting point. Nothing of one Mac's in it:
    /// no sites, search engine, passwords or Spoof Mode's choices.
    static let look: [String: Any] = [
        // The window on Liquid Glass, as clear as it goes, with a little grain.
        "window.glass": true,
        "window.glass.style": "liquid",
        "window.glass.clear": 0.0,
        "window.glass.grain": 0.22,
        GlassTune.onKey: false,
        GlassTune.settingsKey: ["blur": 2.7, "brightness": -0.36, "saturation": 0.72, "tint": "#252A37", "tintAmount": 0.35] as [String: Any],
        "window.menuBarOver": true,
        "window.lightsFullScreen": true,
        "window.squareFolded": false,
        CardGap.key: 5.0,
        // The first space's own glass: Smoky, its colour turned well down.
        "spaces.glass": firstSpaceGlass, // SpaceGlass.key
        // Ardia's look, its glass and the glowing tab, on the clean look; the
        // look's glass and sizes are these already, so it doesn't lay its own
        // over them on the first launch (ArdiaLook.settle).
        ArdiaLook.key: true,
        ArdiaLook.appliedKey: true,
        ArdiaGlass.key: true,
        TabGlow.key: true,
        CleanLook.key: true,
        ArcMode.key: false,
        "look": "system",
        // The column: on the right, on glass, hiding when the window is
        // narrow, with the sidebar's button. Sidebar sizing is off: the clean
        // look's own sizes are these (CleanLook.size), and they wait in it
        // for when it is turned on.
        "sidebar.position": "right",
        SideGlass.key: true,
        SideGlass.tintKey: 0.8,
        "sidebar.width": 248.0,
        "sidebar.foldButton": true,
        "sidebar.hides": true,
        "sidebar.slides": false,
        "sidebar.doorsUp": false,
        "sidebar.roomy": false,
        "sidebar.icons": false,
        "sidebar.icons.crossMiddle": false,
        "sidebar.narrowIcons": true,
        SidebarMeasure.onKey: false,
        SidebarMeasure.settingsKey: CleanLook.sizes,
        "layout.cards": true,
        "column.newTab.hidden": false,
        // Its foot: no bookmarks, extensions or profile buttons.
        "foot.bookmarks.hidden": true,
        "foot.extensions.hidden": true,
        "foot.profile.hidden": true,
        // The address bar in the column, glowing as a page loads.
        "address.place": "side",
        AddressGlow.key: true,
        "extensions.atAddress": false,
        "bookmarks.bar": false,
        // Tabs: in high contrast, glass on pins only, new ones on top; groups
        // apart from the tabs; pins without colours.
        "tabs.liquid": false,
        "tabs.liquid.pins": true,
        "tabs.highContrast": true,
        "tabs.memory": true,
        "tabs.newPlace": "top",
        GroupsAmongTabs.key: false,
        "pins.colours": false,
        "spaces": true,
        "spaces.buttons": true,
        "spaces.dots": true,
        "spaces.links": false,
        // The loading line with the column folded, without the note of a
        // tab opened behind.
        "fold.loadingLine": true,
        "fold.saysOpenedBehind": false,
        "scrollbars.fade": true,
        "motion.downloads": true,
        "motion.snappySpaces": true,
        "hiding.shapes": false,
        "links.little": false,
        "pages.dusk": false,
        "home.theme": "off",
        SelectionSearch.key: true,
        "welcome.stage": false,
        "start.fresh": false,
        // Videos float in the Mac's own picture in picture, on leaving too.
        "float.style": "system",
        "float.leave": true,
        "float.away": false,
    ]

    /// The first space's glass (SpaceGlass, by Space.firstID): a new
    /// install's one space.
    static let firstSpaceGlass: Data = Data(#"""
    {"\#(Space.firstID.uuidString)":{"ardia":true,"intensity":0.09,"clear":0.92,"passThrough":0.95,"controlOpacity":0.49,"grain":0,"tune":{"saturation":0,"tintAmount":0,"blur":0.48,"brightness":-1,"tint":"#1E1F1B"}}}
    """#.utf8)
}
