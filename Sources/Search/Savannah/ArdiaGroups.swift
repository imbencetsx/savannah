import SwiftUI

// [savannah] Ported from Ardia (github.com/ardia-browser/ardia), Copyright 2026
// Mantra Patel, Apache License 2.0.
// [savannah] A tab group as Ardia draws one and works it, with the Ardia
// look (TabGlow.on): Ardia draws a group of tabs as it draws a folder
// (crates/ardia-ui/src/sidebar/group_list.rs, 0.2.51), so the heading is
// ArdiaFolder's: the folder in the group's colour (`group_tint` into
// `folder_palette`), the name in full ink, the chevron after it, and over
// the end on hover an x that closes the group (`close_control`: a group
// that isn't pinned closes). The heading is a row tall, the tabs set in
// under it (GROUP_INDENT, GROUP_INSET). Unlike Ardia, no box round the
// group (`group_surface`): its colour is the folder's alone. Folded, it still shows the page you are on; a
// press then puts that page away, and the next opens it (`header`'s toggle,
// `shown_tab_ids`). Hooked into TabGroups.swift (GroupHeading), Side.swift
// (groupBlock, groupRows) and Browser.swift (`visible`).
enum ArdiaGroups {
    /// With the Ardia look, in the column with names.
    @MainActor static func on(_ prefs: Preferences) -> Bool { TabGlow.on(prefs) }

    /// The heading's height: a row's with the Ardia look, else nil for
    /// Search's.
    @MainActor static var heading: CGFloat? { on(Shared.prefs) ? Shared.prefs.sideRow : nil }

    /// GROUP_INDENT and GROUP_INSET: the tabs set in under the heading.
    static let indent = ArdiaFolder.indent
    static let inset = ArdiaFolder.inset

    /// `group_tint`: Search's group colours (Spaces.colours) as Ardia's.
    static func tint(_ colour: Int?) -> TabGlow.RGBA? {
        let hex: UInt32
        switch colour {
        case 1: hex = 0x4C8DF6 // blue
        case 2: hex = 0x3FB06C // green
        case 3: hex = 0xEE8434 // orange
        case 4: hex = 0xE5534B // red
        case 5: hex = 0x9B6CF0 // violet: Ardia's purple
        default: return nil
        }
        return TabGlow.RGBA(bytes: [UInt8(hex >> 16 & 0xFF), UInt8(hex >> 8 & 0xFF), UInt8(hex & 0xFF), 0xFF])
    }
}

extension Browser {
    /// The tab on screen, as a folded group shows it: none once its
    /// group was pressed to put it away (ArdiaFolder's pinShowing).
    var groupShowing: Tab.ID? { activeSplit?.left ?? pinShowing }

    /// Folded, with the page in front drawn under it.
    func tabGroupHoldsShown(_ group: TabGroup) -> Bool {
        guard group.collapsed, let shown = groupShowing else { return false }
        return tabs.contains { $0.id == shown && $0.groupID == group.id }
    }

    /// A press on a group's heading, as Ardia's.
    func pressTabGroup(_ group: TabGroup) {
        if TabGlow.on(prefs), tabGroupHoldsShown(group) {
            pinShownAway = activeID
            return
        }
        if group.collapsed, let away = pinShownAway,
           tabs.contains(where: { $0.id == away && $0.groupID == group.id }) { pinShownAway = nil }
        toggleTabGroup(group.id)
    }
}
