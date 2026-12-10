import AppKit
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

    func testGroupsLieAboveTheTabsUnlessTurnedOn() {
        Store.settings.removeObject(forKey: GroupsAmongTabs.key)
        XCTAssertFalse(GroupsAmongTabs.on)
        XCTAssertTrue(GroupsAmongTabs.aboveLine(usesGroups: true))
        XCTAssertFalse(GroupsAmongTabs.amongTabs(usesGroups: true))
        GroupsAmongTabs.on = true
        XCTAssertTrue(GroupsAmongTabs.amongTabs(usesGroups: true))
        XCTAssertFalse(GroupsAmongTabs.aboveLine(usesGroups: true))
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
        // Plain smoke with no colour; the colour, darkened, with one.
        XCTAssertEqual(DarkGlass.tint(with: nil), Color(nsColor: NSColor.black.withAlphaComponent(DarkGlass.shade)))
        let green = NSColor(DarkGlass.tint(with: Color(red: 0.2, green: 0.8, blue: 0.3))).usingColorSpace(.sRGB)!
        XCTAssertGreaterThan(green.greenComponent, green.redComponent)
        XCTAssertLessThan(green.greenComponent, 0.8)
        XCTAssertEqual(green.alphaComponent, DarkGlass.shade, accuracy: 0.01)
        // Light mode: white frost, the colour taken toward white.
        XCTAssertEqual(DarkGlass.tint(with: nil, dark: false), Color(nsColor: NSColor.white.withAlphaComponent(DarkGlass.frost)))
        let pale = NSColor(DarkGlass.tint(with: Color(red: 0.2, green: 0.8, blue: 0.3), dark: false)).usingColorSpace(.sRGB)!
        XCTAssertGreaterThan(pale.redComponent, 0.5)
        XCTAssertGreaterThan(pale.greenComponent, pale.redComponent)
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

    /// ⇧⌘C over and over: each time counts, so the toast up replays its pop.
    func testAnnouncingAgainCountsForThatWindowOnly() {
        let one = Browser(record: WindowRecord())
        let two = Browser(record: WindowRecord())
        defer { one.closeAll(); two.closeAll() }
        let before = PopAgain.shared.announced(in: one)
        one.announce("Copied")
        one.announce("Copied")
        XCTAssertEqual(PopAgain.shared.announced(in: one), before + 2)
        XCTAssertEqual(PopAgain.shared.announced(in: two), 0)
        XCTAssertEqual(EnvironmentValues().popAgain, 0)
    }
}
