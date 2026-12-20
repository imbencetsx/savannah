import AppKit

/// No tab called New Tab with nothing in it (savannah, 20 Dec 2026). A window
/// with nothing to put in front is left empty, its field in the middle
/// (Browser's showNothing), instead of given a blank tab (frontBlank); and a
/// blank tab a session kept, outside a pair, doesn't come back. ⌘T's field
/// offers no Open Blank Tab either (Browser.swift's offers).
///
/// Search's tests and probes are written round its blank tab: they keep it,
/// unless a probe asks with SEARCH_PROBE_NO_BLANK.
enum NoBlankTabs {
    static var on: Bool {
        if ProcessInfo.processInfo.environment["SEARCH_PROBE_NO_BLANK"] != nil { return true }
        return !Store.testing && NSClassFromString("XCTestCase") == nil
    }

    /// The tabs of a restored row worth bringing back: a blank one only as
    /// the empty half of a pair, or pinned.
    @MainActor static func kept(_ tabs: [Tab], splits: [TabSplit]) -> [Tab] {
        guard on else { return tabs }
        return tabs.filter { tab in !tab.isBlank || tab.pin != nil || splits.contains { $0.contains(tab.id) } }
    }
}
