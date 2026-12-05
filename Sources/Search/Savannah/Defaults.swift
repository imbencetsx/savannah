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
    /// On until turned off: the address bar in the column, with its panel
    /// (SiteHub), and ⌘T's field floating over the page (OasisOmnibox).
    static let registered: [String: Any] = ["address.shown": true, "newtab.floating": true]
}
