import AppKit
import SwiftUI
import XCTest
@testable import Search

/// Clean look (CleanLook): one switch that gives the column its roomy sizes,
/// the sidebar's button, New Tab on top and the glass, and puts back what it
/// changed when it is turned off; and icons in right-click menus (MenuIcons).
@MainActor
final class CleanLookTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    /// Turned off in the file with where new tabs go changed there too:
    /// that choice stands, even when it is Clean's own `.top`.
    func testAnOutsideNewTabPlaceStandsWhenItGoesOffOutside() {
        let prefs = Preferences()
        let saved = (prefs.newTabPlace, prefs.sidebar, prefs.sideIcons)
        defer {
            prefs.setCleanLook(false)
            (prefs.newTabPlace, prefs.sidebar, prefs.sideIcons) = saved
        }
        for (mine, outside, expected) in [(NewTabPlace.top, NewTabPlace.end, NewTabPlace.end),
                                          (.next, .top, .top),
                                          (.top, .top, .next)] {
            prefs.newTabPlace = .next
            prefs.setCleanLook(true)
            prefs.newTabPlace = mine
            Store.settings.set(outside.rawValue, forKey: "tabs.newPlace")
            Store.settings.set(false, forKey: CleanLook.key)
            prefs.reread()
            XCTAssertFalse(prefs.cleanLook)
            XCTAssertEqual(prefs.newTabPlace, expected, "had \(mine), the file \(outside)")
        }
    }

    func testTheWheelGoesFromWhiteToTheColourAndTheShadeToBlack() {
        XCTAssertEqual(SpaceColourPicker.hex(hue: 0, colour: 0, shade: 1), "#FFFFFF")
        XCTAssertEqual(SpaceColourPicker.hex(hue: 0, colour: 1, shade: 1), "#FF0000")
        XCTAssertEqual(SpaceColourPicker.hex(hue: 0, colour: 1, shade: 0), "#000000")
        // A colour picked is found again where it was picked.
        for at in [CGPoint(x: 0.6, y: 0.3), CGPoint(x: 0.25, y: 0.8)] {
            let hex = SpaceColourPicker.hex(hue: at.x, colour: at.y, shade: 0.7)
            let back = SpaceColourPicker.place(of: hex)
            XCTAssertEqual(back.x, at.x, accuracy: 0.01)
            XCTAssertEqual(back.y, at.y, accuracy: 0.01)
            XCTAssertEqual(SpaceColourPicker.shade(of: hex), 0.7, accuracy: 0.01)
            // And the wheel's point for it is where a click finds it.
            let point = SpaceColourPicker.point(at, size: 200)
            let found = SpaceColourPicker.place(at: point, size: 200)
            XCTAssertEqual(found.x, at.x, accuracy: 0.001)
            XCTAssertEqual(found.y, at.y, accuracy: 0.001)
        }
        XCTAssertEqual(Set(SpaceColourPicker.palette.map(\.name)).count, SpaceColourPicker.palette.count)
    }

    func testAPlainColourIsItsOwnHex() {
        XCTAssertEqual(SpaceColourPicker.hex(of: Color(red: 1, green: 0, blue: 0)), "#FF0000")
        XCTAssertEqual(SpaceColourPicker.hex(of: Spaces.colours[1]), "#4285F5")
    }

    func testTurningItOnAndOffPutsBackWhatItChanged() {
        let prefs = Preferences()
        let saved = (prefs.sidebarSizing, prefs.sideWidth, prefs.foldButton, prefs.newTabPlace, prefs.sideGlass, prefs.sidebar, prefs.sideIcons)
        defer {
            prefs.setCleanLook(false)
            (prefs.sidebarSizing, prefs.sideWidth, prefs.foldButton, prefs.newTabPlace, prefs.sideGlass, prefs.sidebar, prefs.sideIcons) = saved
        }
        (prefs.sidebar, prefs.sideIcons) = (true, false)
        prefs.sidebarSizing = true
        prefs.sideWidth = 251
        prefs.foldButton = false
        prefs.newTabPlace = .next
        prefs.sideGlass = false

        prefs.setCleanLook(true)
        XCTAssertTrue(CleanLook.on(prefs))
        XCTAssertFalse(prefs.sidebarSizing, "Sidebar sizing steps aside so the clean sizes count")
        XCTAssertEqual(prefs.sideWidth, CleanLook.width)
        XCTAssertTrue(prefs.foldButton, "the sidebar's button beside the lights")
        XCTAssertEqual(prefs.newTabPlace, .top)
        XCTAssertTrue(prefs.sideGlass)
        // The sizes savannah's maker set by hand, with Sidebar sizing off.
        XCTAssertEqual(prefs.sidebarSize(.addressHeight), 35.5)
        XCTAssertEqual(prefs.sidebarSize(.pinHeight), 44.5)
        XCTAssertEqual(prefs.sidebarSize(.lightsLeft), 18)
        XCTAssertEqual(prefs.sidebarSize(.lightsTop), 24)
        XCTAssertEqual(prefs.sidebarSize(.inset), 9)
        XCTAssertEqual(prefs.sidebarSize(.tabHeight), 34)
        XCTAssertEqual(prefs.pinMark(in: 44.5), 15.5, "the pinned icon too")

        prefs.setCleanLook(false)
        XCTAssertFalse(prefs.cleanLook)
        XCTAssertTrue(prefs.sidebarSizing)
        XCTAssertEqual(prefs.sideWidth, 251)
        XCTAssertFalse(prefs.foldButton)
        XCTAssertEqual(prefs.newTabPlace, .next)
        XCTAssertFalse(prefs.sideGlass)
    }

    func testWhatWasChangedSinceStays() {
        let prefs = Preferences()
        let saved = (prefs.newTabPlace, prefs.foldButton, prefs.sideWidth)
        defer { prefs.setCleanLook(false); (prefs.newTabPlace, prefs.foldButton, prefs.sideWidth) = saved }
        prefs.newTabPlace = .next
        prefs.setCleanLook(true)
        prefs.newTabPlace = .end
        prefs.setCleanLook(false)
        XCTAssertEqual(prefs.newTabPlace, .end, "changed since: left as it is")
    }

    func testChevronsOnlyInTheCleanLook() {
        XCTAssertEqual(CleanLook.door(back: true, clean: true), "chevron.left")
        XCTAssertEqual(CleanLook.door(back: false, clean: true), "chevron.right")
        XCTAssertEqual(CleanLook.door(back: true, clean: false), "arrow.left")
    }

    func testSettingsHasItsSwitches() throws {
        let ids = SettingsIndex.items.map(\.id)
        let arc = try XCTUnwrap(ids.firstIndex(of: "look.arc"))
        XCTAssertEqual(ids.firstIndex(of: CleanLook.key), arc + 1)
        // The looks, then the page's space, then the menus' icons.
        XCTAssertEqual(ids.firstIndex(of: ArdiaLook.key), arc + 2)
        XCTAssertEqual(ids.firstIndex(of: CardGap.key), arc + 3)
        XCTAssertEqual(ids.firstIndex(of: MenuIcons.key), arc + 4)
        // The looks' own switches are found, their pictures choose them.
        XCTAssertTrue(try XCTUnwrap(SettingsIndex.item(CleanLook.key)).findOnly)
        XCTAssertTrue(SavannahSettingsControl.draws(CleanLook.key))
        XCTAssertTrue(SavannahSettingsControl.draws(MenuIcons.key))
        XCTAssertTrue(SettingsIndex.find("clean").contains { $0.id == CleanLook.key })
    }

    func testMenusGetIconsByTitle() {
        let saved = MenuIcons.on
        defer { MenuIcons.on = saved }
        MenuIcons.on = true
        XCTAssertEqual(MenuIcons.symbol(for: "Close Tab"), "xmark")
        XCTAssertEqual(MenuIcons.symbol(for: "Site Information…"), "info.circle")
        XCTAssertEqual(MenuIcons.symbol(for: "Close 3 Tabs"), "xmark", "by what it starts with")
        XCTAssertNil(MenuIcons.symbol(for: "Zebra"))

        let menu = NSMenu()
        menu.addItem(withTitle: "Pin Tab", action: nil, keyEquivalent: "")
        menu.addItem(withTitle: "Zebra", action: nil, keyEquivalent: "")
        let own = menu.addItem(withTitle: "Copy Link", action: nil, keyEquivalent: "")
        let picture = NSImage(size: NSSize(width: 4, height: 4))
        own.image = picture
        MenuIcons.dress(menu)
        XCTAssertNotNil(menu.items[0].image)
        XCTAssertNil(menu.items[1].image, "one it doesn't know stays as it was")
        XCTAssertTrue(menu.items[2].image === picture, "a picture of its own is kept")

        let choices = NSMenu()
        choices.addItem(withTitle: "New Tab", action: nil, keyEquivalent: "").state = .on
        choices.addItem(withTitle: "Close Tab", action: nil, keyEquivalent: "")
        MenuIcons.dress(choices)
        XCTAssertNil(choices.items[1].image, "a picker's menu is a list of choices")

        MenuIcons.on = false
        let off = NSMenu()
        off.addItem(withTitle: "Pin Tab", action: nil, keyEquivalent: "")
        MenuIcons.dress(off)
        XCTAssertNil(off.items[0].image)
    }

    func testTheLooksShowcasePutsOneOnAndTheOthersOff() {
        let prefs = Preferences()
        let saved = (prefs.sidebar, prefs.sideIcons)
        defer { WindowLook.plain.choose(prefs); (prefs.sidebar, prefs.sideIcons) = saved }
        (prefs.sidebar, prefs.sideIcons) = (true, false)
        WindowLook.plain.choose(prefs)
        XCTAssertEqual(WindowLook.current(prefs), .plain)
        WindowLook.clean.choose(prefs)
        XCTAssertEqual(WindowLook.current(prefs), .clean)
        XCTAssertFalse(prefs.arcMode)
        WindowLook.arc.choose(prefs)
        XCTAssertEqual(WindowLook.current(prefs), .arc)
        XCTAssertFalse(prefs.cleanLook, "one look at a time")
        WindowLook.plain.choose(prefs)
        XCTAssertFalse(prefs.cleanLook || prefs.arcMode)
    }

    func testTheColumnsMenuMovesItToTheOtherSide() {
        let prefs = Preferences()
        let saved = prefs.tabsLayout
        defer { prefs.tabsLayout = saved }
        prefs.tabsLayout = .left
        XCTAssertEqual(SidebarSide.title(prefs), "Move Sidebar to the Right")
        SidebarSide.flip(prefs)
        XCTAssertEqual(prefs.tabsLayout, .right)
        XCTAssertEqual(SidebarSide.title(prefs), "Move Sidebar to the Left")
        SidebarSide.flip(prefs)
        XCTAssertEqual(prefs.tabsLayout, .left)
        prefs.tabsLayout = .top
        XCTAssertNil(SidebarSide.title(prefs), "no column, nothing to move")
        XCTAssertEqual(MenuIcons.symbol(for: "Move Sidebar to the Right"), "sidebar.right")
    }

    func testTheNavigationButtonsAndTheSidebarsAreSized() {
        let prefs = Shared.prefs
        let saved = (prefs.sidebarSizing, prefs.sidebarSizes)
        defer { prefs.setCleanLook(false); (prefs.sidebarSizing, prefs.sidebarSizes) = saved }
        prefs.setCleanLook(false)
        prefs.sidebarSizing = false
        XCTAssertEqual(prefs.sidebarSize(.navigationIcon), 11, "Search's own size by default")
        prefs.sidebarSizing = true
        prefs.setSidebarSize(18, for: .navigationIcon)
        prefs.setSidebarSize(34, for: .navigationButton)
        XCTAssertEqual(prefs.sidebarSize(.navigationIcon), 18)
        XCTAssertEqual(SideBar.foldWidth, 34, "the sidebar's button as wide as the others")
        XCTAssertEqual(CleanLook.doorHeight(18), 30, "room round a larger symbol")
        XCTAssertEqual(CleanLook.doorHeight(nil), 26)
    }

    func testTheTrafficLightsAreTheMacsOwnUnlessGreyIsAskedFor() {
        Store.settings.removeObject(forKey: GreyLights.key)
        XCTAssertFalse(GreyLights.wanted, "in colour, as the Mac draws them")
        let prefs = Preferences()
        XCTAssertTrue(SettingsIndex.apply(GreyLights.key, true, to: prefs))
        XCTAssertTrue(GreyLights.wanted)
        XCTAssertTrue(SettingsIndex.apply(GreyLights.key, false, to: prefs))
        XCTAssertFalse(GreyLights.wanted)
        XCTAssertTrue(SavannahSettingsControl.draws(GreyLights.key))
    }
}
