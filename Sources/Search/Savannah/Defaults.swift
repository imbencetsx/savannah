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
    static let always: [String: Any] = ["address.shown": true, "newtab.floating": true, FloatingAddress.key: true]

    /// savannah's look and ways, where they differ from Search's. The
    /// sidebar stays on the left, Search's side.
    static let look: [String: Any] = [
        // The window on Liquid Glass, tuned darker and clearer.
        "window.glass": true,
        "window.glass.style": "liquid",
        "window.glass.clear": 0.75,
        "window.glass.grain": 0.33,
        GlassTune.onKey: true,
        GlassTune.settingsKey: ["saturation": 1.37, "blur": 0.41, "brightness": -0.38, "tint": "#000000"] as [String: Any],
        "window.menuBarOver": true,
        // The column: the clean look, on glass, at 240, with the sidebar's
        // button, and Sidebar sizing on at these sizes.
        CleanLook.key: true,
        SideGlass.key: true,
        "sidebar.width": 240.0,
        "sidebar.foldButton": true,
        SidebarMeasure.onKey: true,
        SidebarMeasure.settingsKey: [
            "inset": 5.5, "topBar": 39.5, "lightsLeft": 18.0, "lightsTop": 19.5,
            "navigationButton": 28.5, "navigationIcon": 13.0,
            "addressHeight": 35.5, "addressText": 13.5, "addressButton": 20.0,
            "tabHeight": 31.0, "tabText": 13.0, "tabIcon": 15.5, "pinnedTabIcon": 15.0, "tabSpacing": 4.5,
            "pinHeight": 44.5, "pinIcon": 15.5, "pinSpacing": 7.0,
        ] as [String: Double],
        // Its foot: no bookmarks, extensions or profile buttons.
        "foot.bookmarks.hidden": true,
        "foot.extensions.hidden": true,
        "foot.profile.hidden": true,
        // Tabs: on glass, in high contrast, new ones on top.
        "tabs.liquid": true,
        "tabs.highContrast": true,
        "tabs.newPlace": "top",
        "spaces": true,
        // The loading line with the column folded, without the note of a
        // tab opened behind.
        "fold.loadingLine": true,
        "fold.saysOpenedBehind": false,
        "scrollbars.fade": true,
        "motion.downloads": true,
        // Videos float in the Mac's own picture in picture, not on leaving.
        "float.style": "system",
        "float.leave": false,
    ]
}
