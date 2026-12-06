import Foundation

// [savannah] The address opened as Zen opens its own: a click on the address
// bar, or ⌘L with the address bar in sight, brings up the floating field
// over the page (OasisOmnibox) with the page's address chosen, to type over,
// and Return goes there in the same tab, as ⌘L over a page always has.
// Escape or a click on the page puts it away. Off, the address is edited
// where it stands, with its suggestions hanging under it, as in Search.
//
// Settings › Window › Clicking the address opens the floating field, on
// unless turned off. Hooks in Search's files, each marked: the switch
// (Prefs.swift), Browser.edit (Browser.swift) and the address bar's click
// (AddressLine.swift).
enum FloatingAddress {
    static let key = "address.floats"
    static let id = key

    /// Whether ⌘L and a click on the address edit it where it stands:
    /// Search's answer, unless the floating field is asked for.
    @MainActor static func inline(_ prefs: Preferences, search: Bool) -> Bool {
        search && !prefs.addressFloats
    }
}
