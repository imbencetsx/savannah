import SwiftUI

// [savannah] The address bar slides with its space. From one space to the
// next, by a swipe or ⌃1–⌃9, the rows travel side by side (the map,
// SideBar.pages) while the bar over them stood still and changed its words
// at once. Now the bar moves with this space's rows, and the next space's
// bar, its tab in front's address, comes in beside it with that space's
// rows. Out of sight and still between swipes (SwipeShift's park).
struct SpaceAddressSlide<Line: View>: ViewModifier {
    @ObservedObject var browser: Browser
    /// The column's width: how far apart the spaces stand.
    let width: CGFloat
    /// Another space's bar, for its tab in front.
    let line: (Tab) -> Line

    func body(content: Content) -> some View {
        let offset = browser.spaceSwipeOffset
        return content
            .modifier(SwipeShift(offset: offset, across: true))
            .overlay(alignment: .topLeading) {
                ForEach(neighbours, id: \.key) { neighbour in
                    line(neighbour.tab)
                        .modifier(SwipeShift(offset: offset, by: CGFloat(neighbour.slot) * width, across: true, park: width))
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
    }

    /// The spaces either side, as the rows' map has them, each with its tab
    /// in front.
    private var neighbours: [(key: String, slot: Int, tab: Tab)] {
        guard !browser.makingSpace, let at = browser.spaces.firstIndex(where: { $0.id == browser.spaceID }) else { return [] }
        let pages = SideBar.mapPages(browser.spaces.map(\.id), wraps: browser.spacesWrap, at: at) { browser.mapSlot($0, from: at) }
        return pages.compactMap { page in
            guard abs(page.slot) == 1 else { return nil }
            let row = browser.arrivingRow(browser.spaces[page.index].id)
            guard let tab = row.tabs.first(where: { $0.id == row.active }) else { return nil }
            return (page.id, page.slot, tab)
        }
    }
}
