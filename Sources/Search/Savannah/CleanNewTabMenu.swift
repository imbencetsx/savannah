import AppKit

// The Clean look's New Tab chevron (CleanLook.swift): the ways to open a
// tab, and to find or tidy the ones open. Made as it is clicked, so its
// lists are the window's as they are now and nothing is kept up to date
// while it is shut; each item with its picture, which macOS 27 shows only
// when an item asks.

@MainActor
enum CleanNewTabMenu {
    /// Opens the menu with its top-right corner at `corner`, on screen.
    static func pop(_ browser: Browser, under corner: NSPoint) {
        let menu = menu(for: browser)
        menu.popUp(positioning: nil, at: NSPoint(x: corner.x - menu.size.width, y: corner.y), in: nil)
    }

    static func menu(for browser: Browser) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.addItem(item("Search Tabs…", "magnifyingglass") { browser.summon() })
        menu.addItem(.separator())
        menu.addItem(list("Open Tabs", "square.on.square", openTabs(browser).map { tab in
            item(tab.label, image: favicon(tab.icon)) { browser.select(tab) }
        }))
        menu.addItem(list("Recently Closed", "clock.arrow.circlepath", browser.recentlyClosed.prefix(15).map { ghost in
            item(browser.closedTitle(for: ghost), "arrow.uturn.backward") { browser.reopen(ghost) }
        }))
        menu.addItem(.separator())
        menu.addItem(item("New Tab", "plus.square.on.square") { browser.launch() })
        menu.addItem(item("New Window", "macwindow.badge.plus") { Browsers.newWindow() })
        menu.addItem(item("New Private Tab", "eye.slash") { _ = browser.newShyTab() })
        menu.addItem(.separator())
        let duplicates = browser.duplicateTabs
        menu.addItem(item("Close Duplicate Tabs", "square.on.square.dashed", enabled: !duplicates.isEmpty) {
            browser.closeDuplicates()
        })
        menu.addItem(item("Close All Tabs", "xmark", enabled: !openTabs(browser).isEmpty) { browser.clearTabs() })
        return menu
    }

    /// The tabs that come and go: not the pinned ones.
    static func openTabs(_ browser: Browser) -> [Tab] {
        browser.tabs.filter { $0.pin == nil && !$0.bench }
    }

    private static func list(_ title: String, _ symbol: String, _ items: [NSMenuItem]) -> NSMenuItem {
        let parent = item(title, symbol, enabled: !items.isEmpty) {}
        let sub = NSMenu(title: title)
        sub.autoenablesItems = false
        items.forEach(sub.addItem)
        parent.submenu = sub
        return parent
    }

    private static func item(_ title: String, _ symbol: String, enabled: Bool = true,
                             _ run: @escaping () -> Void) -> NSMenuItem {
        item(title, image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil), enabled: enabled, run)
    }

    private static func item(_ title: String, image: NSImage?, enabled: Bool = true,
                             _ run: @escaping () -> Void) -> NSMenuItem {
        let action = Action(run)
        let item = NSMenuItem(title: title, action: #selector(Action.fire), keyEquivalent: "")
        item.target = action
        // The item holds its action: a menu item's target is weak.
        item.representedObject = action
        item.isEnabled = enabled
        item.image = image
        if #available(macOS 27, *) { item.preferredImageVisibility = .visible }
        return item
    }

    /// A tab's favicon at a menu's size; a globe where it has none.
    private static func favicon(_ icon: NSImage?) -> NSImage? {
        guard let icon, let copy = icon.copy() as? NSImage else {
            return NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
        }
        copy.size = NSSize(width: 16, height: 16)
        return copy
    }

    private final class Action: NSObject {
        let run: () -> Void
        init(_ run: @escaping () -> Void) { self.run = run }
        @objc func fire() { MainActor.assumeIsolated { run() } }
    }
}

extension Browser {
    /// Tabs whose page another tab already shows, the one you're on kept
    /// first: pins never count, and the first of each stays.
    var duplicateTabs: [Tab] {
        var seen = Set<String>()
        let open = CleanNewTabMenu.openTabs(self)
        let ordered = open.filter { $0.id == activeID } + open.filter { $0.id != activeID }
        return ordered.filter { tab in
            guard let address = tab.address?.absoluteString else { return false }
            return !seen.insert(address).inserted
        }
    }

    /// Closes them as one, so one ⇧⌘T brings them all back: closed, as
    /// Close Tabs Below closes them, not put away in their groups.
    func closeDuplicates() {
        let going = duplicateTabs
        guard !going.isEmpty else { return }
        closingTogether(.tabs) { _ in closeGoing(going) }
    }
}
