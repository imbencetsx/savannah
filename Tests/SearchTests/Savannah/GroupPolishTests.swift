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

    /// Every popup card Search drew on its white ground with a shadow is on
    /// the copy toast's glass now. A merge that brings a new one fails here
    /// until it is too. A page's favicon mark in a peek isn't a popup.
    func testNoPopupIsLeftOnTheWhite() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let folder = root.appendingPathComponent("Sources/Search")
        let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".swift") }
        XCTAssertFalse(names.isEmpty)
        var left: [String] = []
        for name in names where name != "Peek.swift" {
            let lines = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
                .components(separatedBy: "\n")
            for (at, line) in lines.enumerated() where line.contains(".background(Palette.ground, in: ") {
                let next = lines[(at + 1)..<min(lines.count, at + 5)]
                if next.contains(where: { $0.contains(".shadow(color: .black") }) { left.append("\(name):\(at + 1)") }
            }
        }
        XCTAssertEqual(left, [])
    }

    func testPopupsTakeTheWindowsTint() {
        XCTAssertNil(EnvironmentValues().popupTint)
    }
}
