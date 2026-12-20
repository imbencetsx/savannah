import AppKit

// Icons in right-click menus (Settings › Appearance, savannah): every menu
// that comes up under the pointer, the tabs', the pins', the column's and
// the page's alike, has a symbol beside each item, as the Mac's own menus
// have since macOS 26. Each item is matched by its title, as it opens: an
// item that has a picture of its own keeps it, and one this doesn't know
// stays as it was. The menu bar's menus are left to the Mac. From macOS 27,
// which hides menu pictures unless an item asks for them, each item dressed
// asks.
//
// On unless turned off. Started at launch, from one tagged line in
// Links.swift's applicationDidFinishLaunching.

@MainActor
enum MenuIcons {
    static let key = "menus.icons"

    /// Whether menus get their icons. On unless turned off.
    static var on: Bool {
        get { Store.settings.object(forKey: key) as? Bool ?? true }
        set { Store.settings.set(newValue, forKey: key) }
    }

    private static var watching: [NSObjectProtocol] = []
    /// The menus open now: SwiftUI fills its menus' items again as they
    /// open, pictures and all, so an item of one changed or added is
    /// dressed again, before the menu is drawn.
    private static let open = NSHashTable<NSMenu>.weakObjects()
    /// How many menus have opened since launch, for the bench.
    static var heard = 0

    /// Starts giving the menus their icons as each opens. Once.
    static func start() {
        guard watching.isEmpty else { return }
        let centre = NotificationCenter.default
        watching.append(centre.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { note in
            guard let menu = note.object as? NSMenu else { return }
            MainActor.assumeIsolated {
                heard += 1
                open.add(menu)
                dress(menu)
            }
        })
        watching.append(centre.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: nil) { note in
            guard let menu = note.object as? NSMenu else { return }
            MainActor.assumeIsolated { open.remove(menu) }
        })
        for name in [NSMenu.didChangeItemNotification, NSMenu.didAddItemNotification] {
            watching.append(centre.addObserver(forName: name, object: nil, queue: nil) { note in
                guard let menu = note.object as? NSMenu else { return }
                MainActor.assumeIsolated {
                    guard let index = note.userInfo?["NSMenuItemIndex"] as? Int, index < menu.numberOfItems,
                          opened(menu) != nil, dresses(menu) else { return }
                    dress(menu.items[index])
                }
            })
        }
    }

    /// The open menu `menu` is, or is inside.
    private static func opened(_ menu: NSMenu) -> NSMenu? {
        var at: NSMenu? = menu
        while let menu = at {
            if open.contains(menu) { return menu }
            at = menu.supermenu
        }
        return nil
    }

    /// Gives a menu, and the menus inside it, their icons: not the menu
    /// bar's, and nothing while it is off.
    static func dress(_ menu: NSMenu) {
        guard dresses(menu) else { return }
        fill(menu, depth: 0)
    }

    /// Whether a menu is one to dress: while it is on, not the menu bar's,
    /// and not a choice's menu (a pop-up button, a picker), which ticks the
    /// one chosen and is a list of choices, not of things to do.
    private static func dresses(_ menu: NSMenu) -> Bool {
        on && !inMenuBar(menu) && !menu.items.contains { $0.state == .on }
    }

    private static func fill(_ menu: NSMenu, depth: Int) {
        for item in menu.items {
            dress(item)
            if let submenu = item.submenu, depth < 3 { fill(submenu, depth: depth + 1) }
        }
    }

    /// One item its icon, if it has none and this knows one for it; one
    /// that came with its own (SwiftUI's `systemImage:`) shown as it is.
    private static func dress(_ item: NSMenuItem) {
        guard !item.isSeparatorItem, !item.isSectionHeader else { return }
        if item.image == nil {
            guard let symbol = symbol(for: item.title),
                  let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) else { return }
            item.image = image
        }
        // From macOS 27 the Mac hides a menu item's picture unless the item
        // asks for it to be seen. Through Search's own helper (MenuImages.swift),
        // which leaves it out where the macOS 27 SDK isn't there to build with.
        if !item.drawsImage { item.showImageAlways() }
    }

    private static func inMenuBar(_ menu: NSMenu) -> Bool {
        guard let bar = NSApp.mainMenu else { return false }
        var at: NSMenu? = menu
        while let menu = at {
            if menu === bar { return true }
            at = menu.supermenu
        }
        return false
    }

    // MARK: - which symbol

    /// The symbol for an item by its title, or nil for one this doesn't
    /// know. Exact titles first, then what a title starts with, then words
    /// in it.
    static func symbol(for title: String) -> String? {
        let plain = title
            .replacingOccurrences(of: "…", with: "")
            .replacingOccurrences(of: "...", with: "")
            .trimmingCharacters(in: .whitespaces)
        guard !plain.isEmpty else { return nil }
        if let exact = exact[plain] { return exact }
        let lower = plain.lowercased()
        for (start, symbol) in starts where lower.hasPrefix(start) { return symbol }
        for (word, symbol) in words where lower.contains(word) { return symbol }
        return nil
    }

    private static let exact: [String: String] = [
        // Tabs
        "New Tab": "plus.square.on.square", "New Window": "macwindow.badge.plus",
        "New Private Tab": "eye.slash", "New Tab in Group": "plus.rectangle.on.folder",
        "Duplicate Tab": "plus.square.on.square", "Duplicate": "plus.square.on.square",
        "Reopen Closed Tab": "arrow.uturn.backward", "Close Tab": "xmark", "Close Window": "xmark.rectangle",
        "Close Other Tabs": "xmark.square", "Close Tabs Below": "arrow.down.to.line", "Close Tabs Above": "arrow.up.to.line",
        "Close Tabs to the Right": "arrow.right.to.line",
        "Pin Tab": "pin", "Unpin Tab": "pin.slash", "Pin": "pin", "Unpin": "pin.slash",
        "Pin Tab as Row": "pin", "Pin Split View": "pin",
        "Move Sidebar to the Right": "sidebar.right", "Move Sidebar to the Left": "sidebar.left",
        "Hide Sidebar": "sidebar.left", "Show Sidebar": "sidebar.left", "Keep the Sidebar Out": "sidebar.left",
        "Sidebar Settings": "gearshape",
        "Back to Pinned Page": "arrow.uturn.backward", "Replace Pinned Page with Current URL": "arrow.triangle.2.circlepath",
        "Put Tab to Sleep": "moon.zzz", "Unload Tab": "moon.zzz", "Put Away": "tray.and.arrow.down",
        "Rename Tab": "pencil", "Rename": "pencil", "Rename Group": "pencil", "Rename Folder": "pencil",
        "Rename…": "pencil", "Edit": "pencil", "Edit Address": "pencil",
        "Move to New Window": "macwindow.on.rectangle", "Open in New Window": "macwindow",
        "Open in New Tab": "plus.square.on.square", "Open in Private Tab": "eye.slash",
        "Open in Small Window": "pip", "Open in Split View": "rectangle.split.2x1",
        "Open in Side Panel": "sidebar.right", "Open": "arrow.up.forward.square",
        "Open All in New Tabs": "square.on.square", "Open All in New Window": "macwindow",
        "Open All in Tab Group": "square.stack", "Open Login Page": "person.crop.circle",
        "Swap Pages": "arrow.left.arrow.right", "Separate Split Tabs": "rectangle.split.2x1.slash",
        "Remove from Split View": "rectangle.split.2x1.slash", "Add Page to Split View": "rectangle.split.2x1",
        "Focus Left Page": "rectangle.lefthalf.filled", "Focus Right Page": "rectangle.righthalf.filled",
        "New Group": "folder.badge.plus", "Ungroup Tabs": "folder.badge.minus", "Close Group": "xmark.square",
        "Remove from Group": "folder.badge.minus", "Fold All Groups": "rectangle.compress.vertical",
        "Unfold All Groups": "rectangle.expand.vertical",
        "New Folder": "folder.badge.plus", "New Folder Inside": "folder.badge.plus",
        "New Live Folder": "dot.radiowaves.left.and.right", "New Live Folder Inside": "dot.radiowaves.left.and.right",
        "Delete Folder": "trash", "Delete Folder and Pins": "trash", "Remove from Folder": "folder.badge.minus",
        "Stop Sound in Tab": "speaker.slash", "Mute Tab": "speaker.slash", "Unmute Tab": "speaker.wave.2",
        "Float Video": "pip.enter", "Reading Mode": "text.page",
        "Summarize Page": "text.append", "Ask About This Page": "bubble.left.and.text.bubble.right",
        "Search Tabs": "magnifyingglass", "Next Tab": "chevron.right", "Previous Tab": "chevron.left",
        "Next Visited Tab": "arrow.right", "Previous Visited Tab": "arrow.left",
        "Archived Tabs": "archivebox", "Colour": "paintpalette", "Color": "paintpalette",
        "Change Letter": "character", "New Space": "plus.rectangle.on.rectangle", "New Profile": "person.crop.circle.badge.plus",
        "Spoof Mode Settings": "theatermasks", "Site Information": "info.circle", "Site Settings": "switch.2",
        "Show in Folder": "folder", "Show Bookmarks": "book", "Hide Bookmarks Bar": "eye.slash",
        "Export Spaces": "square.and.arrow.up", "Export Bookmarks": "square.and.arrow.up",
        "Add to New Tabs": "plus.square.dashed", "Add This Page to New Tabs": "plus.square.dashed",
        "Top of Pinned Rows": "arrow.up.to.line", "Top Level": "arrow.up.to.line",
        "Hide Elements": "eye.slash", "Edit Site Style": "paintbrush", "Remove Style": "paintbrush",
        "Run on This Site": "play", "Hidden on This Site": "eye.slash", "Manage Extensions": "puzzlepiece.extension",
        // The page
        "Back": "chevron.left", "Forward": "chevron.right", "Go back": "chevron.left",
        "Reload": "arrow.clockwise", "Reload Page": "arrow.clockwise", "Refresh": "arrow.clockwise",
        "Reload Page From Origin": "arrow.clockwise.circle", "Stop": "xmark",
        "Copy": "doc.on.doc", "Cut": "scissors", "Paste": "doc.on.clipboard",
        "Paste and Match Style": "doc.on.clipboard", "Paste and Go": "arrow.right.doc.on.clipboard",
        "Select All": "selection.pin.in.out", "Delete": "trash", "Remove": "minus.circle",
        "Copy Link": "link", "Copy Address": "link", "Copy Addresses": "link", "Copy Clean Link": "link.badge.plus",
        "Copy as Markdown Link": "text.badge.checkmark", "Copy as Markdown Links": "text.badge.checkmark", "Reload Every": "clock.arrow.circlepath", "Stop Reloading": "stop.circle", "Copy Link Address": "link",
        "Open Link": "arrow.up.forward.square", "Open Link in New Tab": "plus.square.on.square",
        "Open Link in New Window": "macwindow", "Open Link in Background": "square.on.square",
        "Download Linked File": "arrow.down.circle", "Download Linked File As": "arrow.down.circle",
        "Open Image in New Window": "photo", "Open Image in New Tab": "photo",
        "Save Image As": "square.and.arrow.down", "Download Image": "arrow.down.circle",
        "Copy Image": "photo.on.rectangle", "Copy Image Address": "link",
        "Copy Subject": "person.and.background.dotted",
        "Open Video in New Window": "play.rectangle", "Download Video": "arrow.down.circle",
        "Copy Video Address": "link", "Show Controls": "slider.horizontal.below.rectangle",
        "Hide Controls": "slider.horizontal.below.rectangle", "Loop": "repeat", "Mute": "speaker.slash",
        "Enter Full Screen": "arrow.up.left.and.arrow.down.right", "Picture in Picture": "pip.enter",
        "Enter Picture in Picture": "pip.enter",
        "Look Up": "character.book.closed", "Translate": "translate",
        "Inspect Element": "hammer", "Web Inspector": "hammer", "JavaScript Console": "terminal",
        "Share": "square.and.arrow.up", "Print": "printer", "Save Page As": "square.and.arrow.down",
        "Export as PDF": "doc.richtext", "Find on Page": "magnifyingglass", "Find Next": "chevron.down",
        "Find Previous": "chevron.up", "Zoom In": "plus.magnifyingglass", "Zoom Out": "minus.magnifyingglass",
        "Actual Size": "1.magnifyingglass", "Capture": "camera.viewfinder",
        "Speech": "waveform", "Start Speaking": "play", "Stop Speaking": "stop",
        "Spelling and Grammar": "textformat.abc", "Substitutions": "textformat.alt",
        "Show Substitutions": "textformat.alt", "Transformations": "textformat", "Font": "textformat.size",
        "Writing Tools": "apple.writing.tools", "Services": "gearshape.2", "AutoFill": "key",
        "Passwords": "key", "Show History": "clock", "Clear History": "clock.badge.xmark",
        "Downloads": "arrow.down.circle", "Settings": "gearshape", "Options": "slider.horizontal.3",
        "Reset to Default": "arrow.counterclockwise", "Clear Shortcut": "delete.left",
        "Developer Mode": "hammer", "Send Feedback": "envelope", "What's New": "sparkles", "Welcome": "hand.wave",
        "Add": "plus", "Save": "square.and.arrow.down", "Hide": "eye.slash", "Show": "eye",
        "Allow": "checkmark", "Always allow": "checkmark.seal", "Don't allow": "nosign", "Refuse": "nosign",
        "Never here": "nosign", "Cancel": "xmark", "Try again": "arrow.clockwise",
    ]

    /// What a title starts with: for titles with a name or a count in them.
    private static let starts: [(String, String)] = [
        ("close ", "xmark"), ("pin ", "pin"), ("unpin ", "pin.slash"), ("put ", "moon.zzz"),
        ("open ", "arrow.up.forward.square"), ("copy ", "doc.on.doc"), ("remove ", "minus.circle"),
        ("search with ", "magnifyingglass"), ("search ", "magnifyingglass"), ("always open ", "pin.circle"),
        ("stop opening ", "nosign"), ("move to ", "arrow.right.square"), ("move ", "arrow.right.square"),
        ("rename ", "pencil"), ("new ", "plus"), ("add ", "plus"), ("delete ", "trash"),
        ("download ", "arrow.down.circle"), ("save ", "square.and.arrow.down"), ("share ", "square.and.arrow.up"),
        ("show ", "eye"), ("hide ", "eye.slash"), ("mute ", "speaker.slash"), ("unmute ", "speaker.wave.2"),
        ("go to ", "arrow.right"), ("reload ", "arrow.clockwise"), ("about ", "info.circle"),
        ("quit ", "power"), ("bring ", "tray.and.arrow.down"), ("send ", "paperplane"),
    ]

    /// Words in a title, last.
    private static let words: [(String, String)] = [
        ("split", "rectangle.split.2x1"), ("space", "square.stack.3d.up"), ("profile", "person.crop.circle"),
        ("bookmark", "book"), ("extension", "puzzlepiece.extension"), ("link", "link"), ("image", "photo"),
        ("video", "play.rectangle"), ("folder", "folder"), ("group", "square.stack"), ("window", "macwindow"),
        ("tab", "square.on.square"),
    ]
}
