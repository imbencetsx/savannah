import Foundation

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
    /// Search's answer, unless the floating field is asked for.
    @MainActor static func inline(_ prefs: Preferences, search: Bool) -> Bool {
        search && !prefs.addressFloats
    }

    /// Where each window's address bar is, in the window, as last laid out.
    @MainActor private static var anchors: [ObjectIdentifier: CGRect] = [:]

    /// The address bar laid out here, in the window's coordinates.
    @MainActor static func place(_ browser: Browser, _ frame: CGRect) {
        anchors[ObjectIdentifier(browser)] = frame
    }

    /// Whether the field goes where the address bar is: the address bar
    /// in sight and laid out, and the field ⌘L's or the bar's, not ⌘T's or
    /// the tab switcher's, nor over a peek, which has a place of its own.
    @MainActor static func anchored(_ browser: Browser) -> Bool {
        guard browser.prefs.addressFloats, !browser.launching, !browser.summoning, !browser.peekInFront,
              browser.addressLineInSight, let frame = anchors[ObjectIdentifier(browser)] else { return false }
        return frame.width > 0 && frame.height > 0
    }

    /// The address bar's place, for the field, while it goes there.
    @MainActor static func anchor(for browser: Browser) -> CGRect? {
        anchored(browser) ? anchors[ObjectIdentifier(browser)] : nil
    }

    /// Whether the field is open over the bar now: the bar's own words step
    /// aside under it, so they don't read through the glass.
    @MainActor static func covers(_ browser: Browser) -> Bool {
        browser.fieldOnWindow && anchored(browser)
    }
}
