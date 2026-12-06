import SwiftUI
import XCTest
@testable import Search

/// Arc mode (ArcMode.swift): off unless turned on; on, the tabs in a column
/// and the page on a card, put back as they were when it goes off; the
/// window washed where a space has no colour, the column's raised greys,
/// roomier sizes and a softer card, and none of it with Arc mode off.
@MainActor
final class ArcModeTests: XCTestCase {
    private let keys = ["sidebar", "sidebar.icons", "sidebar.position", "layout.cards", "sidebar.roomy",
                        ArcMode.key, ArcMode.beforeKey, SidebarMeasure.onKey, SidebarMeasure.settingsKey]
    private var saved: [(String, Any?)] = []

    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func setUp() {
        super.setUp()
        saved = keys.map { ($0, Store.settings.object(forKey: $0)) }
        keys.forEach(Store.settings.removeObject(forKey:))
    }

    override func tearDown() {
        for (key, value) in saved {
            if let value { Store.settings.set(value, forKey: key) } else { Store.settings.removeObject(forKey: key) }
        }
        super.tearDown()
    }

    func testOffByDefaultAndThenSearchsOwn() {
        let prefs = Preferences()
        XCTAssertFalse(prefs.arcMode)
        XCTAssertNil(ArcMode.wash(prefs))
        XCTAssertNil(ArcMode.greys(prefs, onFrame: true))
        XCTAssertEqual(ArcMode.cardRadius(prefs, search: Metrics.cardRadius), Metrics.cardRadius)
        XCTAssertFalse(ArcMode.softCard(prefs))
        XCTAssertEqual(prefs.defaultSidebarSize(.tabHeight), 28, "Search's row")
    }

    func testTurningOnLaysTheTabsOutAsArcAndOffPutsThemBack() {
        let prefs = Preferences()
        prefs.tabsLayout = .top
        prefs.cards = false
        prefs.setArcMode(true)
        XCTAssertTrue(prefs.arcMode)
        XCTAssertEqual(prefs.tabsLayout, .left)
        XCTAssertTrue(prefs.cards)
        XCTAssertTrue(Preferences().arcMode, "kept")

        prefs.setArcMode(false)
        XCTAssertFalse(prefs.arcMode)
        XCTAssertEqual(prefs.tabsLayout, .top, "the tabs back across the top")
        XCTAssertFalse(prefs.cards, "the page off its card again")
        XCTAssertNil(Store.settings.object(forKey: ArcMode.beforeKey))
    }

    func testWhatWasAlreadyArcsStaysWhenTurnedOff() {
        let prefs = Preferences()
        prefs.tabsLayout = .left
        prefs.cards = true
        prefs.setArcMode(true)
        prefs.setArcMode(false)
        XCTAssertEqual(prefs.tabsLayout, .left)
        XCTAssertTrue(prefs.cards)
    }

    func testALayoutChosenWhileOnIsKept() {
        let prefs = Preferences()
        prefs.tabsLayout = .top
        prefs.setArcMode(true)
        prefs.tabsLayout = .right
        prefs.setArcMode(false)
        XCTAssertEqual(prefs.tabsLayout, .right, "a change made since isn't undone")
    }

    func testRoomierRowsAndTallerTilesUnlessSidebarSizingSaysOtherwise() {
        let prefs = Preferences()
        prefs.setArcMode(true)
        XCTAssertEqual(prefs.sideRow, 34)
        XCTAssertEqual(prefs.pinSquare, 44)
        XCTAssertEqual(prefs.sideRowGap, 3)
        prefs.roomyTabs = true
        XCTAssertEqual(prefs.sideRow, 38)
        XCTAssertEqual(prefs.pinSquare, 50)
        prefs.roomyTabs = false

        prefs.sidebarSizing = true
        prefs.setSidebarSize(30, for: .tabHeight)
        XCTAssertEqual(prefs.sideRow, 30, "a size chosen in Sidebar sizing wins")
        XCTAssertEqual(prefs.pinSquare, 44, "the rest still Arc mode's")
        prefs.resetSidebarSizes()
        prefs.sidebarSizing = false

        prefs.setArcMode(false)
        XCTAssertEqual(prefs.sideRow, 28)
    }

    func testRaisedGreysOnlyBesideTheCard() throws {
        let prefs = Preferences()
        prefs.setArcMode(true)
        XCTAssertNil(ArcMode.greys(prefs, onFrame: false), "on a white ground, Search's own")
        let greys = try XCTUnwrap(ArcMode.greys(prefs, onFrame: true))
        // Lighter than the window under it: white, where Search's are black.
        for (name, strength) in [(NSAppearance.Name.aqua, 0.84), (.darkAqua, 0.135)] {
            var white: CGFloat = 0, alpha: CGFloat = 0
            try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                NSColor(greys.wash).usingColorSpace(.deviceGray)?.getWhite(&white, alpha: &alpha)
            }
            XCTAssertEqual(white, 1, accuracy: 0.01, "\(name.rawValue): the live row is white, raised off the window")
            XCTAssertEqual(alpha, strength, accuracy: 0.01, name.rawValue)
        }
    }

    func testTheWindowIsWashedWhereTheSpaceHasNoColour() {
        let prefs = Preferences()
        prefs.setArcMode(true)
        XCTAssertEqual(ArcMode.wash(prefs), .gradient(ArcMode.gradient))
        XCTAssertEqual(ArcMode.gradient.colours.count, 2)
        prefs.setArcMode(false)
        XCTAssertNil(ArcMode.wash(prefs))
    }

    func testTheCardIsRounderAndSoftButEdgeToEdgeStaysSquare() {
        let prefs = Preferences()
        prefs.setArcMode(true)
        XCTAssertEqual(ArcMode.cardRadius(prefs, search: Metrics.cardRadius), ArcMode.cardRadius)
        XCTAssertGreaterThan(ArcMode.cardRadius, Metrics.cardRadius)
        XCTAssertEqual(ArcMode.cardRadius(prefs, search: 0), 0, "edge to edge, no corners")
        XCTAssertTrue(ArcMode.softCard(prefs))
    }

    func testSettingsHasItsSwitchAfterTheTabsLayout() throws {
        let ids = SettingsIndex.items.map(\.id)
        let layout = try XCTUnwrap(ids.firstIndex(of: "tabs.layout"))
        XCTAssertEqual(ids.firstIndex(of: ArcMode.key), layout + 1)
        XCTAssertTrue(SavannahSettings.isOurs(try XCTUnwrap(SettingsIndex.item(ArcMode.key))))
        XCTAssertFalse(SettingsIndex.find("arc mode").isEmpty)
        XCTAssertFalse(SettingsIndex.find("zen").isEmpty)
        XCTAssertTrue(SavannahSettingsControl.draws(ArcMode.key))

        let prefs = Preferences()
        XCTAssertTrue(SettingsIndex.apply(ArcMode.key, true, to: prefs))
        XCTAssertTrue(prefs.arcMode)
        XCTAssertEqual(SettingsIndex.values(prefs)["look.arc.on"] as? Bool, true)
        XCTAssertFalse(SettingsIndex.apply(ArcMode.key, "yes", to: prefs), "only a switch's value")
        XCTAssertTrue(SettingsIndex.apply(ArcMode.key, false, to: prefs))
        XCTAssertFalse(prefs.arcMode)
    }
}
