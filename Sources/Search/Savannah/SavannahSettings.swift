import Foundation

// [savannah] Savannah's part of Settings' index: the rows Search doesn't
// have (Spoof Mode, Page on a card, Glass tuning, Sidebar sizing), the few of Search's rows
// savannah says differently, and the name. SettingsIndex keeps Search's rows
// as Search writes them and calls in here from five tagged lines: `groups`,
// `items`, `applies`, `needs`, and the bench's `values` and `apply`.
enum SavannahSettings {
    static let groups: [SettingsGroup] = [
        // Drawn by SpoofSettingsPage itself; here so the find field reaches it.
        .init(id: "spoof", page: .spoof, title: "Spoof Mode", icon: "theatermasks"),
        // Every glass setting together, on a page of its own, under
        // pictures of each glass (SettingsLook's GlassChoice).
        .init(id: "glass", page: .glass, title: "Behind the window", icon: "drop"),
    ]

    /// Search's groups with savannah's, each of ours after the one it
    /// follows (at the end when that one is gone).
    static func placed(_ search: [SettingsGroup]) -> [SettingsGroup] {
        var all = search.filter { !dropped.contains($0.id) }.map { group in
            // Without iCloud, Handoff is what's left of syncing.
            group.id == "devices" && !iCloud
                ? SettingsGroup(id: group.id, page: group.page, title: "Other devices", icon: "iphone") : group
        }
        for group in groups {
            let after = group.id == "glass" ? all.firstIndex { $0.id == "theme" } : nil
            all.insert(group, at: after.map { $0 + 1 } ?? all.endIndex)
        }
        return all
    }

    /// Search's groups savannah has no use for: News by email and the
    /// iPhone beta sign people up to Office Commun's lists for Search, not
    /// for savannah (the What's New card and the welcome already leave them
    /// out, IPhoneAsk.on).
    static let dropped: Set<String> = ["news"]

    /// savannah doesn't sync with iCloud: that needs a paid Apple developer
    /// account and a container of its own. Handoff stays.
    static let iCloud = false

    /// Search's glass rows, moved into the Glass group; the ones its
    /// pictures choose (Glass, Glass style) found by the find field only.
    private static let toGlass: Set<String> = ["window.glass", "window.glass.style", "window.glass.clear", "window.glass.grain", "tabs.liquid.pins"]
    private static let byPicture: Set<String> = ["window.glass", "window.glass.style", "tabs.liquid"]

    // MARK: - rows

    /// Search's rows with savannah's: each of ours after the row of Search's
    /// it belongs beside (at the end when that row is gone), Search's own
    /// with the name and the lines savannah changed.
    static func woven(into search: [SettingsItem]) -> [SettingsItem] {
        var rows = search.filter { !dropped.contains($0.group) }.map(patched)
        for (row, anchor) in beside {
            let at = rows.firstIndex { $0.id == anchor }.map { $0 + 1 } ?? rows.endIndex
            rows.insert(row, at: at)
        }
        return rows + spoof + sizing + tuning
    }

    /// Whether a row is savannah's own, not one of Search's.
    static func isOurs(_ item: SettingsItem) -> Bool {
        ours.contains(item.id)
    }
    private static let ours = Set((beside.map(\.0) + spoof + sizing + tuning).map(\.id))

    /// Rows that go after a row of Search's.
    private static let beside: [(SettingsItem, after: String)] = [
        (SettingsItem(id: QuitAgain.key, group: "browser", icon: "command",
                      title: "Press ⌘Q twice to quit", detail: "The first ⌘Q asks for a second, so a slip doesn't close every window",
                      more: "A single ⌘Q, pressed by mistake for ⌘W or ⌘A, no longer closes every window: it puts up Press ⌘Q again to quit, and a second ⌘Q while that is up quits. Holding ⌘Q down doesn't count as twice. Quit from the menu or the Dock still quits at once.",
                      keys: [QuitAgain.key], words: ["quit", "cmd q", "command q", "twice", "again", "chrome", "accident", "mistake"]),
         after: "quit.confirm"),
        (SettingsItem(id: "general.engine", group: "browser", icon: "globe",
                      title: "Browser engine", detail: "Relaunch to switch. Chromium has separate site data and runs without Shield.",
                      more: "WebKit is the default. Chromium runs regular websites inside Savannah. Choose View › Open Copy in WebKit for extensions, password autofill, Reading Mode, media permissions or Spoof Mode. Private tabs, local files, custom proxies and website data controls use WebKit.",
                      keys: [SavannahEngine.key], words: ["chromium", "chrome", "webkit", "rendering"]),
         after: "general.default"),
        (SettingsItem(id: "look.arc", group: "window", icon: "sparkles",
                      title: "Page on a card", detail: "Tabs down the side, the page raised on a soft card, the window in colour",
                      more: "How the window looks: the tab you're on raised off the column, the pinned squares as tiles, roomier rows, a gradient where a space has no colour of its own. Turning it on puts the tabs on the left and the page on a card; turning it off puts back what was there. With Liquid Glass on, the rows and tiles are glass. It changes the look only.",
                      keys: [ArcMode.key],
                      words: ["arc", "zen", "dia", "theme", "look", "style", "vertical tabs", "card", "gradient", "colour", "color", "favorites", "essentials"],
                      findOnly: true), // chosen by its picture at the page's top (LookShowcase)
         after: "tabs.layout"),
        (SettingsItem(id: CleanLook.key, group: "window", icon: "rectangle.leadinghalf.inset.filled",
                      title: "Roomy sidebar", detail: "More room around the rows, chevrons at the far end, a dashed line under the pins",
                      more: "The sidebar drawn plainly and roomily: the window's buttons set in from the corner with the sidebar's button beside them, back, forward and reload at the far end as chevrons, the site alone in the address bar with its buttons under the pointer, a dashed line between the pinned tiles and the tabs, and New Tab on top. With Liquid Glass on, the address bar, the tiles and the tab you're on are glass. Turning it off puts back what it changed.",
                      keys: [CleanLook.key],
                      words: ["clean", "simple", "minimal", "ardia", "dia", "arc", "glass", "liquid glass", "spacing", "roomy", "chevrons", "theme", "look", "style", "dashed"],
                      findOnly: true), // chosen by its picture at the page's top (LookShowcase)
         after: "look.arc"),
        (SettingsItem(id: ArdiaLook.key, group: "window", icon: "paintbrush.pointed",
                      title: "Soft sidebar", detail: "Taller rows, softer titles that fade out at their end, a springy press",
                      more: "Titles other than the tab you're on are a little softer, and a long one fades out at its end instead of ending in an ellipsis. A press on a tab springs back. Turning it on sets Sidebar sizing to its sizes (rows 34 points tall and 3 apart, 16-point icons, 41-point pinned tiles), Glass tuning to its Smoky look and Glass to Smoky glass; change any of them after as you like.",
                      keys: [ArdiaLook.key],
                      words: ["ardia", "dia", "arc", "glass", "blur", "smoky", "sizes", "fade", "look", "style", "theme"]),
         after: CleanLook.key),
        (SettingsItem(id: ArdiaGlass.key, group: "glass", icon: "smoke",
                      title: "Smoky glass", detail: "A soft, dark blur tinted by the space's colours. Each space can choose its own",
                      more: "The Mac's darkest blur of what is behind the window, a smoky base, then the space's colours as much as its Intensity and Pass-through blur say, and its grain. A space's Colour… sets those two, and Glass: Smoky or the Glass style above, for that space alone. Off, spaces that haven't chosen wear the Glass style, with Transparency and Glass tuning.",
                      keys: [ArdiaGlass.key],
                      words: ["ardia", "smoky", "glass", "blur", "intensity", "pass-through", "material", "transparency", "dark"],
                      parent: "window.glass", findOnly: true), // chosen by its picture (GlassChoice)
         after: "window.glass.style"),
        (SettingsItem(id: CardGap.key, group: "window", icon: "rectangle.inset.filled",
                      title: "Space around the page", detail: "How far the page sits from the window's edges and the sidebar",
                      keys: [CardGap.key],
                      words: ["border", "gap", "margin", "padding", "edge", "inset", "card", "page", "webview", "thin", "small"],
                      kind: .wide), // its pictures under the words
         after: ArdiaLook.key),
        (SettingsItem(id: MenuIcons.key, group: "window", icon: "contextualmenu.and.cursorarrow",
                      title: "Icons in right-click menus", detail: "A symbol beside each item, in every menu a right-click brings up",
                      more: "The tabs', the pins', the sidebar's and the page's menus each show a symbol beside every item, so the one you want is found at a glance. The menu bar's menus are left as the Mac draws them.",
                      keys: [MenuIcons.key],
                      words: ["menu", "context menu", "right click", "icons", "symbols", "clean", "simple"]),
         after: CardGap.key),
        (SettingsItem(id: GreyLights.key, group: "window", icon: "circle.grid.3x3.circle",
                      title: "Grey window buttons", detail: "Close, minimise and zoom stay grey until the pointer is on them",
                      keys: [GreyLights.key],
                      words: ["traffic lights", "window buttons", "close", "minimize", "minimise", "zoom", "grey", "gray", "colour", "color"]),
         after: MenuIcons.key),
        (SettingsItem(id: FloatingAddress.id, group: "window", icon: "macwindow.and.cursorarrow",
                      title: "Floating address field",
                      detail: "A click on the address opens it over the page, ready to type over",
                      more: "A click on the address bar, or ⌘L, brings up the floating field in the middle of the page with the page's address chosen. Type to search or go somewhere else, and Return goes there in the same tab; Escape puts it away. Off, the address is edited where it stands, with its suggestions under it.",
                      keys: [FloatingAddress.key],
                      words: ["zen", "arc", "address bar", "url bar", "url", "floating", "command bar", "cmd l", "click", "popup", "centre", "center", "liquid glass"],
                      parent: "address.shown"),
         after: "address.place"),
        (SettingsItem(id: AddressGlow.key, group: "window", icon: "sparkle",
                      title: "Glow while loading", detail: "A soft glow around the address bar while a page loads",
                      keys: [AddressGlow.key], words: ["address bar", "glow", "loading"], parent: "address.shown"),
         after: FloatingAddress.id),
        (SettingsItem(id: WelcomeStyle.key, group: "window", icon: "sun.horizon",
                      title: "Animated welcome", detail: "Show moving lights and glass on the welcome screens",
                      keys: [WelcomeStyle.key], words: ["welcome", "stage", "animation", "onboarding"]),
         after: GreyLights.key),
        (SettingsItem(id: CleanCopy.key, group: "links", icon: "link.badge.plus",
                      title: "Copy links without trackers", detail: "⇧⌘C and Copy as Markdown Link leave out what only tracks a click",
                      more: "The address you copy loses the parameters that only say where a click came from, like utm_source or fbclid, and the line that says it was copied says so too. Anything that might matter to the page stays, and an address with a signature is copied as it is.",
                      keys: [CleanCopy.key],
                      words: ["copy", "link", "url", "address", "clean", "trackers", "tracking", "utm", "fbclid", "dia", "markdown", "privacy"]),
         after: "links.little.tabs"),
        (SettingsItem(id: SelectionSearch.key, group: "links", icon: "text.magnifyingglass",
                      title: "Search button on selected words", detail: "Select words on a page and a Search button comes up over them",
                      more: "Select some words with the mouse and a small Search button comes up over them, on dark glass. A click searches them with your search engine in a new tab. It goes again with the selection, or on a click, a key or a scroll. Words in a field you type in are left alone.",
                      keys: [SelectionSearch.key],
                      words: ["select", "selection", "highlight", "search", "look up", "lookup", "words", "text", "dia", "arc", "popup", "bubble"]),
         after: CleanCopy.key),
        (SettingsItem(id: "window.glass.tuning", group: "glass", icon: "slider.horizontal.3",
                      title: "Glass tuning", detail: "Experimental: the glass's own blur, saturation, brightness and colour",
                      keys: [GlassTune.onKey],
                      words: ["glass", "liquid glass", "blur", "saturation", "brightness", "colour", "color", "tint", "customize", "experimental", "beta"],
                      parent: "window.glass"),
         after: "window.glass.grain"),
        (SettingsItem(id: "sidebar.sizing", group: "tablook", icon: "slider.horizontal.3",
                      title: "Sidebar sizing", detail: "Experimental: the sidebar's own sizes, in points",
                      keys: [SidebarMeasure.onKey],
                      words: ["size", "width", "height", "spacing", "density", "customize", "experimental", "beta"]),
         after: "tabs.liquid.pins"),
        (SettingsItem(id: TabGlow.key, group: "tablook", icon: "light.max",
                      title: "Glowing tab highlight", detail: "The tab you're on lit in soft white, with a fine edge and a glow",
                      more: "The tab you're on stands on a soft white, with a hairline edge and a faint glow beneath it, and the light glides from tab to tab as you move. It takes the place of the Liquid Glass tab's pane and the grey. Pinned squares keep their own look.",
                      keys: [TabGlow.key],
                      words: ["highlight", "selected", "current tab", "active tab", "glow", "light", "white", "ardia", "row"],
                      findOnly: true), // chosen by its picture (TabHighlight)
         after: "tabs.liquid"),
        (SettingsItem(id: SideGlass.key, group: "glass", icon: "square.stack.3d.up",
                      title: "Glass in the sidebar", detail: "The address bar, pinned squares and the tab you're on as panes of glass",
                      more: "Everything in the sidebar that stood on grey stands on the Mac's own Liquid Glass: the address bar and each pinned square are clear glass, and the pinned square and the tab you're on are the fuller glass, with a breath of white. Only while the window is Liquid Glass, with titles in the column.",
                      keys: [SideGlass.key],
                      words: ["glass", "liquid glass", "sidebar", "pins", "pinned", "favourites", "favorites", "address bar", "tiles", "arc", "zen", "dia", "translucent"]),
         after: "tabs.liquid.pins"),
        (SettingsItem(id: SideGlass.tintKey, group: "glass", icon: "drop.halffull",
                      title: "Glass tint", detail: "How strongly the sidebar's glass is tinted",
                      keys: [SideGlass.tintKey],
                      words: ["glass", "tint", "amount", "opacity", "ardia", "liquid glass"],
                      parent: SideGlass.key),
         after: SideGlass.key),
        (SettingsItem(id: TabHoverCard.key, group: "pins", icon: "rectangle.and.hand.point.up.left",
                      title: "Tab card on hover", detail: "Rest the pointer on a tab for its site, with Pin, Bookmark and Split",
                      more: "After the pointer rests on a tab in the sidebar for a moment, a card beside the sidebar shows its icon, title and site, with buttons to pin it, bookmark it and open it in split view. Move onto the card to use it. It takes the place of Preview every tab on hover for rows; pinned squares keep their preview.",
                      keys: [TabHoverCard.key],
                      words: ["hover", "card", "preview", "peek", "ardia", "pin", "bookmark", "split", "tooltip"]),
         after: "tabs.preview"),
        (SettingsItem(id: GroupsAmongTabs.key, group: "tablook", icon: "square.stack",
                      title: "Tab groups among the tabs", detail: "Under the dashed line, each on a card of its own, not up with the pins",
                      more: "A group lies under the line and over the New Tab row, with the tabs, set apart by a soft card, a rail down its tabs in its colour and a dot by its name. Folded, it shows its tabs' icons and how many there are. Clear still keeps it. Off, groups stand above the line with the pins.",
                      keys: [GroupsAmongTabs.key],
                      words: ["groups", "tab groups", "folders", "dia", "chrome", "pins", "pinned", "line", "sidebar"]),
         after: "sidebar.sizing"),
    ]

    /// Spoof Mode (SpoofSettingsPage draws these; listed for the find field,
    /// which shows each switch as it stands, SavannahSettingsControl).
    private static let spoof: [SettingsItem] = [
        .init(id: "spoof.sites", group: "spoof", icon: "theatermasks", title: "Spoof Mode websites",
              detail: "The websites Spoof Mode is on for, each with or without its subdomains",
              words: ["spoof", "prism", "stealth", "user agent", "disguise", "site rules"], findOnly: true),
        .init(id: "spoof.stayActive", group: "spoof", icon: "person.crop.circle.badge.checkmark", title: "Stay active",
              detail: "Teams and the like keep showing you available", words: ["spoof", "teams", "available", "green", "away", "idle", "presence", "status", "slack"], findOnly: true),
        .init(id: "spoof.focus", group: "spoof", icon: "eye", title: "Focus & document visibility",
              detail: "The page is always visible and focused", words: ["spoof", "blur", "tab switch", "visibility"], findOnly: true),
        .init(id: "spoof.fullscreen", group: "spoof", icon: "arrow.up.left.and.arrow.down.right", title: "Fullscreen lock",
              detail: "The page always reports fullscreen", words: ["spoof", "full screen", "resize"], findOnly: true),
        .init(id: "spoof.resolutionLock", group: "spoof", icon: "aspectratio", title: "Resolution lock",
              detail: "The page keeps your display's full-screen resolution all the time",
              words: ["spoof", "resolution", "aspect ratio", "letterbox", "full screen", "screen size", "keeper"], findOnly: true),
        .init(id: "spoof.keyboard", group: "spoof", icon: "keyboard", title: "Selective keyboard listener filtering",
              detail: "Shortcuts are hidden from key listeners", words: ["spoof", "keys", "shortcuts"], findOnly: true),
        .init(id: "spoof.clipboard", group: "spoof", icon: "doc.on.clipboard", title: "Clipboard event protection",
              detail: "Copy, cut and paste events are hidden from page scripts", words: ["spoof", "copy", "paste"], findOnly: true),
        .init(id: "spoof.rightClick", group: "spoof", icon: "contextualmenu.and.cursorarrow", title: "Force enable right-click menu",
              detail: "Pages cannot block the context menu", words: ["spoof", "context menu", "right click"], findOnly: true),
        .init(id: "spoof.selection", group: "spoof", icon: "character.cursor.ibeam", title: "Text selection protection",
              detail: "Select text anywhere; pages can't read the selection", words: ["spoof", "select", "highlight"], findOnly: true),
        .init(id: "spoof.screenshare", group: "spoof", icon: "rectangle.on.rectangle", title: "Screenshare surface spoofing",
              detail: "Share this tab or a screen, reported as a full screen or a tab", words: ["spoof", "screen share", "getDisplayMedia", "tab share"], findOnly: true),
        .init(id: "spoof.cursor", group: "spoof", icon: "cursorarrow.rays", title: "Screenshare cursor containment",
              detail: "The shared pointer parks inside the edge it left through", words: ["spoof", "pointer", "mouse"], findOnly: true),
        .init(id: "spoof.drm", group: "spoof", icon: "lock.shield", title: "DRM capability spoofing",
              detail: "Report the key systems the chosen browser would have", words: ["spoof", "widevine", "playready", "eme"], findOnly: true),
        .init(id: "spoof.os", group: "spoof", icon: "desktopcomputer", title: "OS & platform spoofing",
              detail: "Windows 11, Linux or macOS", words: ["spoof", "windows", "linux", "platform"], findOnly: true),
        .init(id: "spoof.browser", group: "spoof", icon: "safari", title: "Browser identity spoofing",
              detail: "Chrome, Edge, Firefox or Safari", words: ["spoof", "user agent", "chrome", "edge", "firefox"], findOnly: true),
    ]

    /// One line under Sidebar sizing for each size, and its reset.
    private static let sizing: [SettingsItem] = SidebarMeasure.allCases.map { measure in
        SettingsItem(id: measure.id, group: "tablook", icon: "slider.horizontal.3",
                     title: measure.title, detail: "", keys: [measure.key], words: ["sidebar sizing"],
                     within: "sidebar.sizing")
    } + [
        SettingsItem(id: "sidebar.size.reset", group: "tablook", icon: "arrow.counterclockwise",
                     title: "Default sidebar sizes", detail: "", words: ["restore", "reset"],
                     within: "sidebar.sizing"),
    ]

    /// One line under Glass tuning for each knob, its colour and its reset.
    private static let tuning: [SettingsItem] = [
        SettingsItem(id: GlassLook.settingsID, group: "glass", icon: "sparkles.rectangle.stack",
                     title: "Looks", detail: "Mac, Smoky, Frosted or Clear, with one click",
                     keys: [GlassTune.settingsKey],
                     words: ["glass tuning", "glass", "preset", "look", "ardia", "smoky", "dark", "frosted", "clear", "arc", "dia"],
                     within: "window.glass.tuning"),
    ] + GlassKnob.allCases.map { knob in
        SettingsItem(id: knob.id, group: "glass", icon: "slider.horizontal.3",
                     title: knob.title, detail: knob.detail, keys: [GlassTune.settingsKey], words: ["glass tuning", "glass"],
                     within: "window.glass.tuning")
    } + [
        SettingsItem(id: GlassTune.tintID, group: "glass", icon: "paintpalette",
                     title: "Glass colour", detail: "The colour Colour strength lays over the glass",
                     keys: [GlassTune.settingsKey], words: ["glass tuning", "glass", "tint", "color", "colour"],
                     within: "window.glass.tuning"),
        SettingsItem(id: GlassTune.resetID, group: "glass", icon: "arrow.counterclockwise",
                     title: "Default glass tuning", detail: "", words: ["restore", "reset", "glass tuning"],
                     within: "window.glass.tuning"),
    ]

    /// A row of Search's as savannah says it: under its name, and with the
    /// lines savannah's own behaviour changes. A change keyed to Search's
    /// words does nothing once Search rewrites them, so a merge never
    /// conflicts here; it only falls back to Search's line.
    private static func patched(_ item: SettingsItem) -> SettingsItem {
        var title = item.title, detail = item.detail, more = item.more, words = item.words
        switch item.id {
        case "window.glass.clear":
            // Settings has it with spaces on too (see `applies`).
            if detail == "From the space's colour on the glass to clear glass" {
                detail = "Adjusts how much shows through the glass. Also in a space's Colour…"
            }
        case "tabs.liquid":
            // The glass rides the sidebar as icons only too (see `applies`).
            more = more?.replacingOccurrences(of: "It bends the tabs it passes over.",
                                              with: "It bends the tabs it passes over, and the sidebar as icons only too.")
        case "tabs.newAfterLast":
            // Savannah leaves no new tab by default (SavannahDefaults).
            if title == "Leave a new tab when the last tab closes" {
                title = "Closing the last tab"
                detail = "By default, the window shows a pin or stays empty"
                words.append("new tab")
            }
        default: break
        }
        // Glass on pinned squares, a line of the Liquid Glass tab's row, is a
        // row of its own under Glass now the tab's highlight is a picture.
        let unwrapped = item.id == "tabs.liquid.pins"
        return SettingsItem(id: item.id, group: toGlass.contains(item.id) ? "glass" : item.group, icon: item.icon,
                            title: named(title), detail: named(detail), more: more.map(named),
                            keys: item.keys, words: words, kind: item.kind,
                            parent: unwrapped ? "tabs.liquid" : item.parent,
                            findOnly: item.findOnly || byPicture.contains(item.id), advanced: item.advanced,
                            within: unwrapped ? nil : item.within)
    }

    /// Search's words with savannah's name where they mean the app: not
    /// "Search with" and "Search a site" (searching), "Search for iPhone"
    /// (Search's iPhone app), or a path on disk.
    static func named(_ text: String) -> String {
        guard text.contains("Search") else { return text }
        return text.replacingOccurrences(of: #"(?<![/\w])Search(?![/\w]| with\b| a site\b| for iPhone\b)"#,
                                         with: NSRegularExpression.escapedTemplate(for: BrowserBrand.name),
                                         options: .regularExpression)
    }

    // MARK: - when a row counts

    /// Whether a row counts, where savannah decides it; nil for Search's
    /// own answer.
    @MainActor static func applies(_ item: SettingsItem, _ prefs: Preferences) -> Bool? {
        // A build with no updater has nothing to say about updates.
        if item.group == "updates", !Updater.enabled { return false }
        // No iCloud rows: savannah doesn't sync with iCloud (`iCloud`).
        if item.id == "icloud" || item.id == "icloud.erase", !iCloud { return false }
        if item.id.hasPrefix(SidebarMeasure.idPrefix) { return prefs.sidebar && !prefs.sideIcons && prefs.sidebarSizing }
        if item.id.hasPrefix(GlassTune.idPrefix) { return prefs.glass && prefs.glassTuning }
        switch item.id {
        // One look, Roomy (CleanLook): Card and Classic are no longer offered.
        case "look.arc": return false
        case QuitAgain.key: return !prefs.confirmsQuit
        case CleanLook.key: return false
        case FloatingAddress.id, AddressGlow.key: return prefs.addressLine
        case "sidebar.sizing": return prefs.sidebar && !prefs.sideIcons
        case SideGlass.key: return SideGlass.available(prefs)
        case SideGlass.tintKey: return SideGlass.on(prefs)
        case TabHoverCard.key: return prefs.sidebar && !prefs.sideIcons
        case TabGlow.key: return prefs.sidebar && !prefs.sideIcons
        case ArdiaGlass.key: return prefs.glass
        // The glass rides the sidebar as icons only too.
        case "tabs.liquid": return LiquidTab.available
        // In Settings with spaces on too, not only in a space's Colour…: it is
        // one setting for every space, and was hard to find there alone.
        case "window.glass.clear", "window.glass.grain", "window.glass.tuning": return prefs.glass
        default: return nil
        }
    }

    /// What a dimmed row says, where savannah decides it; nil for Search's.
    static func needs(_ item: SettingsItem) -> String? {
        if item.id.hasPrefix(SidebarMeasure.idPrefix) { return "Only with Sidebar sizing on and titles in the column" }
        if item.id.hasPrefix(GlassTune.idPrefix) { return "Only with Glass and Glass tuning on" }
        switch item.id {
        case "sidebar.sizing", CleanLook.key, TabGlow.key: return "Only with titles in the column"
        case SideGlass.key: return "Only with Liquid Glass on and titles in the column"
        case ArdiaGlass.key: return "Only with Glass on"
        case FloatingAddress.id, AddressGlow.key: return "Only with the address bar on"
        case "window.glass.tuning": return "Only with Glass on"
        case QuitAgain.key: return "Confirm before quitting asks instead"
        case "tabs.liquid": return "Liquid Glass needs macOS 26"
        case "pages.dusk": return "Only while \(BrowserBrand.name) isn't set to Light"
        case "inspector.dark": return "Only while \(BrowserBrand.name) isn't set to Dark"
        default: return nil
        }
    }

    // MARK: - for the bench

    /// Savannah's controls as Settings shows them (Tests/settings_layout.py).
    @MainActor static func values(_ prefs: Preferences) -> [String: Any] {
        [
            SavannahEngine.key: Store.settings.bool(forKey: SavannahEngine.key),
            "look.arc.on": prefs.arcMode,
            "look.clean.on": prefs.cleanLook,
            "menus.icons.on": MenuIcons.on,
            "window.lights.grey.on": GreyLights.wanted,
            "address.floats.on": prefs.addressFloats,
            AddressGlow.key: AddressGlow.wanted,
            WelcomeStyle.key: WelcomeStyle.stage,
            CleanCopy.key: CleanCopy.wanted,
            SelectionSearch.key: SelectionSearch.wanted,
            QuitAgain.key: QuitAgain.wanted,
            ArdiaLook.key: ArdiaLook.wanted,
            TabHoverCard.key: TabHoverCard.wanted,
            TabGlow.key: TabGlow.wanted,
            CardGap.key: Double(CardGap.points),
            ArdiaGlass.key: ArdiaGlass.wanted,
            GroupsAmongTabs.key: GroupsAmongTabs.on,
            "sidebar.glass.on": prefs.sideGlass,
            "sidebar.sizing.on": prefs.sidebarSizing,
            "window.glass.tuning.on": prefs.glassTuning,
            "window.glass.tune": Dictionary(uniqueKeysWithValues: GlassKnob.allCases.map { ($0.rawValue, prefs.glassTune[$0] as Any) } + [("tint", prefs.glassTune.tint as Any)]),
            "sidebar.sizes": Dictionary(uniqueKeysWithValues: SidebarMeasure.allCases.map { ($0.rawValue, Double(prefs.sidebarSize($0))) }),
        ]
    }

    /// One of savannah's controls moved as Settings moves it: whether it
    /// took, or nil for an id that is Search's.
    @MainActor static func apply(_ id: String, _ value: Any, to prefs: Preferences) -> Bool? {
        if let measure = SidebarMeasure(settingsID: id) {
            guard let size = value as? Double, size.isFinite else { return false }
            prefs.setSidebarSize(CGFloat(size), for: measure)
            return true
        }
        if let knob = GlassKnob(settingsID: id) {
            guard let amount = value as? Double, amount.isFinite else { return false }
            prefs.glassTune[knob] = amount
            return true
        }
        switch id {
        case "general.engine", SavannahEngine.key:
            guard let on = value as? Bool else { return false }
            Store.settings.set(on, forKey: SavannahEngine.key)
            if !on { EngineCookies.leavingChromium() }
        case ArcMode.key:
            guard let on = value as? Bool else { return false }
            prefs.setArcMode(on)
        case CleanLook.key:
            guard let on = value as? Bool else { return false }
            prefs.setCleanLook(on)
        case MenuIcons.key:
            guard let on = value as? Bool else { return false }
            MenuIcons.on = on
            prefs.objectWillChange.send()
        case GreyLights.key:
            guard let on = value as? Bool else { return false }
            GreyLights.wanted = on
            prefs.objectWillChange.send()
        case AddressGlow.key:
            guard let on = value as? Bool else { return false }
            AddressGlow.wanted = on
            prefs.objectWillChange.send()
        case WelcomeStyle.key:
            guard let on = value as? Bool else { return false }
            WelcomeStyle.stage = on
            prefs.objectWillChange.send()
        case CleanCopy.key:
            guard let on = value as? Bool else { return false }
            CleanCopy.wanted = on
            prefs.objectWillChange.send()
        case SelectionSearch.key:
            guard let on = value as? Bool else { return false }
            SelectionSearch.wanted = on
            prefs.objectWillChange.send()
        case QuitAgain.key:
            guard let on = value as? Bool else { return false }
            QuitAgain.wanted = on
            prefs.objectWillChange.send()
        case ArdiaLook.key:
            guard let on = value as? Bool else { return false }
            ArdiaLook.wanted = on
            if on { ArdiaLook.apply(prefs) }
            prefs.objectWillChange.send()
        case TabHoverCard.key:
            guard let on = value as? Bool else { return false }
            TabHoverCard.wanted = on
            prefs.objectWillChange.send()
        case TabGlow.key:
            guard let on = value as? Bool else { return false }
            TabGlow.wanted = on
            prefs.objectWillChange.send()
        case ArdiaGlass.key:
            guard let on = value as? Bool else { return false }
            ArdiaGlass.wanted = on
            prefs.objectWillChange.send()
        case CardGap.key:
            guard let points = value as? Double, points.isFinite else { return false }
            CardGap.set(CGFloat(points))
            prefs.objectWillChange.send()
        case GroupsAmongTabs.key:
            guard let on = value as? Bool else { return false }
            GroupsAmongTabs.on = on
            prefs.objectWillChange.send()
        case FloatingAddress.key:
            guard let on = value as? Bool else { return false }
            prefs.addressFloats = on
        case SideGlass.key:
            guard let on = value as? Bool else { return false }
            prefs.sideGlass = on
        case GlassTune.tintID:
            guard let hex = value as? String, GlassTune.colour(hex: hex) != nil else { return false }
            prefs.glassTune.tint = hex.uppercased()
        case "sidebar.size.reset":
            guard value as? Bool == true else { return false }
            prefs.resetSidebarSizes()
        case "window.glass.tuning":
            guard let on = value as? Bool else { return false }
            prefs.glassTuning = on
        case GlassLook.settingsID:
            guard let name = value as? String, let look = GlassLook(rawValue: name) else { return false }
            prefs.glassTune = look.tune
        case GlassTune.resetID:
            guard value as? Bool == true else { return false }
            prefs.glassTune = .standard
        default:
            return nil
        }
        return true
    }
}

extension Array where Element == SettingsItem {
    /// Search's rows with savannah's woven in (see SavannahSettings).
    func savannah() -> [SettingsItem] { SavannahSettings.woven(into: self) }
}
