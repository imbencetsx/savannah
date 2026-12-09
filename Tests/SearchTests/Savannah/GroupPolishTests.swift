import SwiftUI
import XCTest
@testable import Search

/// Tab groups among the tabs (GroupPolish.swift), the sound bars
/// (SoundBars.swift) and the popups' glass (ToastGlass.swift).
@MainActor
final class GroupPolishTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func tearDown() {
        Store.settings.removeObject(forKey: GroupsAmongTabs.key)
        super.tearDown()
    }

    func testGroupsLieAmongTheTabsUnlessTurnedOff() {
        XCTAssertTrue(GroupsAmongTabs.on, "on unless turned off")
        XCTAssertTrue(GroupsAmongTabs.amongTabs(usesGroups: true))
        XCTAssertFalse(GroupsAmongTabs.aboveLine(usesGroups: true))
        GroupsAmongTabs.on = false
        XCTAssertTrue(GroupsAmongTabs.aboveLine(usesGroups: true), "above the line, as Search has them")
        XCTAssertFalse(GroupsAmongTabs.amongTabs(usesGroups: true))
    }

    func testNoGroupsAreAnywhereWithGroupsOff() {
        XCTAssertFalse(GroupsAmongTabs.amongTabs(usesGroups: false))
        XCTAssertFalse(GroupsAmongTabs.aboveLine(usesGroups: false))
    }

    func testAGroupWearsItsColourOrNone() {
        XCTAssertNil(GroupInk.colour(nil))
        XCTAssertNil(GroupInk.colour(0), "None")
        XCTAssertNil(GroupInk.colour(Spaces.colours.count), "out of range")
        XCTAssertEqual(GroupInk.colour(2), Spaces.colours[2])
    }

    func testTheSoundBarsRiseAndFallButNeverVanish() {
        for bar in 0..<3 {
            let heights = stride(from: 0.0, through: 3, by: 0.05).map { SoundBars.height(bar: bar, at: $0) }
            XCTAssertGreaterThanOrEqual(heights.min()!, 0.3)
            XCTAssertLessThanOrEqual(heights.max()!, 1.0001)
            XCTAssertGreaterThan(heights.max()! - heights.min()!, 0.5, "seen to move")
        }
        XCTAssertNotEqual(SoundBars.height(bar: 0, at: 1), SoundBars.height(bar: 1, at: 1), "not as one")
    }

    func testThePopupsTakeTheSpacesColourLightly() {
        XCTAssertLessThan(ToastGlass<RoundedRectangle>.strength(dark: false), 0.5)
        XCTAssertLessThan(ToastGlass<RoundedRectangle>.strength(dark: true), 0.5)
        let browser = Browser(record: WindowRecord())
        defer { browser.closeAll() }
        XCTAssertEqual(ToastTint.colour(for: browser), AddressGlow.colours(for: browser).first)
    }
}
