import AppKit

// [savannah] Copying a page's address the way Dia does it: ⇧⌘C and Copy as
// Markdown Link leave out what only tracks where a click came from
// (CleanLink's list), and say so when they did; copied from a right-click
// menu, the line says ⇧⌘C does it from anywhere, the first few times; and
// tabs picked together copy as a list of Markdown links. Hooked into
// Browser.copyAddress and copyMarkdownLink, and TabMenu's many-tabs menu.

enum CleanCopy {
    static let key = "copy.clean"
    /// Whether Copy Address leaves trackers out. On unless turned off.
    static var wanted: Bool {
        get { Store.settings.object(forKey: key) as? Bool ?? true }
        set { Store.settings.set(newValue, forKey: key) }
    }

    /// The address to put in the clipboard: without its trackers while the
    /// setting is on.
    static func link(_ url: URL, cleaning: Bool = wanted) -> URL {
        cleaning ? CleanLink.clean(url) : url
    }

    /// What the line says once the address is in the clipboard: whether
    /// anything was taken out, and, copied from a menu, how to do it with
    /// the keys.
    static func said(original: URL, copied: URL, fromMenu: Bool) -> String {
        let words = copied == original ? "Copied current URL!" : "Copied a clean link, without trackers"
        return fromMenu && Hint.due() ? words + " Next time, ⇧⌘C" : words
    }

    /// The keys' hint, said the first few times an address is copied from a
    /// menu, then left alone.
    enum Hint {
        static let key = "copy.hint.shown"
        static let times = 3

        static func due(in store: UserDefaults = Store.settings) -> Bool {
            let shown = store.integer(forKey: key)
            guard shown < times else { return false }
            store.set(shown + 1, forKey: key)
            return true
        }
    }
}

extension Browser {
    /// Tabs picked together, as Markdown: one linked title a line, each
    /// address without its trackers while Copy Address leaves them out.
    static func markdownList(_ tabs: [Tab], cleaning: Bool = CleanCopy.wanted) -> String {
        tabs.compactMap { tab in
            tab.address.map { "- " + markdownLink(ownTitle(of: tab), CleanCopy.link($0, cleaning: cleaning)) }
        }
        .joined(separator: "\n")
    }

    /// The picked tabs' links, as a Markdown list, in the clipboard.
    func copyPickedAsMarkdown() {
        let picked = pickedTabs.filter { $0.isWeb && $0.address != nil }
        let markdown = Self.markdownList(picked)
        guard !markdown.isEmpty else { return }
        NSPasteboard.general.clearContents()
        guard NSPasteboard.general.setString(markdown, forType: .string) else { return }
        announce(picked.count == 1 ? "1 Markdown link copied" : "\(picked.count) Markdown links copied")
    }
}
