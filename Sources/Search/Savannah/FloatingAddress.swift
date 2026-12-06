import Foundation
import Observation

// [savannah] The address opened as Zen opens its own: a click on the address
// bar, or ⌘L with the address bar in sight, opens the floating field right
// where the bar is (OasisOmnibox's `anchor`), wider than the bar and on the
// same glass, with the page's address chosen to type over and the
// suggestions under it. Return goes there in the same tab, as ⌘L over a
// page always has; Escape or a click on the page puts it away. Off, the
// address is edited inside the bar, as in Search.
//
// Settings › Window › Clicking the address opens the floating field, on
// unless turned off. Hooks in Search's files, each marked: the switch
// (Prefs.swift), Browser.edit and Browser.fieldOnWindow (Browser.swift),
// the window's field (App.swift) and the address bar's click and place
// (AddressLine.swift).
enum FloatingAddress {
    static let key = "address.floats"
    static let id = key

    /// Whether ⌘L and a click on the address edit it where it stands:
    /// Search's answer, unless the floating field is asked for. A blank
    /// tab's is edited in the bar too: the field in the middle is already
    /// its own, and the bar is where the click was.
    @MainActor static func inline(_ prefs: Preferences, search: Bool, blank: Bool = false) -> Bool {
        search && (!prefs.addressFloats || blank)
    }

    /// The three places Search draws the address bar: the column
    /// (Side.swift), the row of tabs on top (TabBar.swift) and the bar
    /// above the page (Toolbar.swift).
    enum Bar: Hashable { case side, top, toolbar }

    /// The bar in sight in this window's layout, as App.swift chooses it.
    /// Another may still be laid out, out of sight or on its way out, so
    /// each is kept apart and only this one is opened over.
    @MainActor static func bar(in browser: Browser) -> Bar {
        if browser.prefs.toolbar { return .toolbar }
        return !browser.prefs.sidebar && !browser.folded ? .top : .side
    }

    /// Where each window's bars are, in the window, as last laid out:
    /// observed, so the field follows a bar that moves while it is open.
    @MainActor @Observable final class Places {
        var frames: [Key: CGRect] = [:]
    }

    struct Key: Hashable {
        let browser: ObjectIdentifier
        let bar: Bar
    }

    @MainActor private static let places = Places()

    /// A bar laid out here, in the window's coordinates.
    @MainActor static func place(_ browser: Browser, _ frame: CGRect, at bar: Bar? = nil) {
        let key = Key(browser: ObjectIdentifier(browser), bar: bar ?? Self.bar(in: browser))
        if places.frames[key] != frame { places.frames[key] = frame }
    }

    /// A bar gone from the window: nothing is opened where it was.
    @MainActor static func forget(_ browser: Browser, at bar: Bar) {
        places.frames[Key(browser: ObjectIdentifier(browser), bar: bar)] = nil
    }

    /// Whether the field goes where the address bar is: the address bar
    /// in sight and laid out, and the field ⌘L's or the bar's, not ⌘T's or
    /// the tab switcher's, nor over a peek, which has a place of its own.
    @MainActor static func anchored(_ browser: Browser) -> Bool {
        anchor(for: browser) != nil
    }

    /// The address bar's place, for the field, while it goes there.
    @MainActor static func anchor(for browser: Browser) -> CGRect? {
        guard browser.prefs.addressFloats, !browser.launching, !browser.summoning, !browser.peekInFront,
              browser.addressLineInSight,
              let frame = places.frames[Key(browser: ObjectIdentifier(browser), bar: bar(in: browser))],
              frame.width > 0, frame.height > 0 else { return nil }
        return frame
    }

    /// Whether the field is open over the bar now: the bar's own words step
    /// aside under it, so they don't read through the glass.
    @MainActor static func covers(_ browser: Browser) -> Bool {
        browser.fieldOnWindow && anchored(browser)
    }

    /// A split's pane too narrow for the field in its middle, with its
    /// site chip and send button: the window draws it instead, high up.
    nonisolated static let roomyPane: CGFloat = 424

    /// Decided as the field opens and kept while it is up: a window resized
    /// across the line would otherwise move the field from the pane to the
    /// window, a new field that selects what was typed, for the next key to
    /// replace. Not over a peek, whose field is the window's already.
    @MainActor static func cramped(_ browser: Browser) -> Bool {
        let id = ObjectIdentifier(browser)
        guard browser.editing, !browser.peekInFront, browser.activeSplit != nil else {
            opened[id] = nil
            return false
        }
        if let was = opened[id], was.tab == browser.activeID, was.launching == browser.launching { return was.cramped }
        let width = browser.active?.built?.bounds.width ?? 0
        let now = width > 0 && width < roomyPane
        opened[id] = Opened(tab: browser.activeID, launching: browser.launching, cramped: now)
        return now
    }

    private struct Opened {
        let tab: Tab.ID?
        let launching: Bool
        let cramped: Bool
    }

    @MainActor private static var opened: [ObjectIdentifier: Opened] = [:]

    /// A click on the address bar. A blank tab's field in the middle may
    /// already be up: the bar takes over from it, with what was typed.
    @MainActor static func click(_ browser: Browser, blank: Bool) {
        if !browser.editing {
            browser.edit()
            browser.inlineEdit = inline(browser.prefs, search: true, blank: blank)
        } else if blank, !browser.editingInline, !browser.launching, !browser.summoning {
            let words = browser.typed
            browser.edit()
            browser.inlineEdit = true
            if !words.isEmpty { browser.typed = words }
        }
    }

    /// The bar's field just came up in place of another (a blank tab's in
    /// the middle, on its way out): the keys can be left with the window as
    /// that one goes. Given to the bar's field, if nothing else took them.
    @MainActor static func settleKeys(_ browser: Browser) {
        for delay in [0.15, 0.45, 0.8] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak browser] in
                guard let browser, browser.editing, browser.editingInline else { return }
                AddressField.keysToShown(for: browser)
            }
        }
    }
}
