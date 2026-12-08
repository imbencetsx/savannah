import XCTest
@testable import Search

/// Liquid Glass sidebar (SideGlass): a switch of its own, off unless turned
/// on, that counts only while the window is Liquid Glass with titles in the
/// column; the pins lit brighter than the column, the one you're on most.
@MainActor
final class SideGlassTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testCountsOnlyOnLiquidGlassWithTitlesInTheColumn() throws {
        try XCTSkipUnless(LiquidTab.available, "Liquid Glass needs macOS 26")
        let prefs = Preferences()
        let saved = (prefs.sideGlass, prefs.glass, prefs.glassStyle, prefs.sidebar, prefs.sideIcons)
        defer { (prefs.sideGlass, prefs.glass, prefs.glassStyle, prefs.sidebar, prefs.sideIcons) = saved }
        (prefs.glass, prefs.glassStyle, prefs.sidebar, prefs.sideIcons) = (true, .liquid, true, false)

        prefs.sideGlass = false
        XCTAssertFalse(SideGlass.on(prefs), "off unless turned on")
        prefs.sideGlass = true
        XCTAssertTrue(SideGlass.on(prefs))
        prefs.glassStyle = .frosted
        XCTAssertFalse(SideGlass.on(prefs), "only on Liquid Glass")
        prefs.glassStyle = .liquid
        prefs.sideIcons = true
        XCTAssertFalse(SideGlass.on(prefs), "only with titles in the column")
        prefs.sideIcons = false
        prefs.glass = false
        XCTAssertFalse(SideGlass.on(prefs), "only with the glass window")
    }

    func testThePinsAreBrighterAndTheOneYoureOnBrightest() {
        for dark in [true, false] {
            let address = SideGlass.light(.address, dark: dark)
            let pin = SideGlass.light(.pin, dark: dark)
            let hovered = SideGlass.light(.pinHovered, dark: dark)
            let live = SideGlass.light(.pinLive, dark: dark)
            XCTAssertLessThan(address, pin)
            XCTAssertLessThan(pin, hovered)
            XCTAssertLessThan(hovered, live)
        }
    }

    func testSettingsHasItsSwitch() throws {
        let ids = SettingsIndex.items.map(\.id)
        XCTAssertEqual(ids.firstIndex(of: SideGlass.key), try XCTUnwrap(ids.firstIndex(of: "tabs.liquid.pins")) + 1)
        XCTAssertTrue(SavannahSettingsControl.draws(SideGlass.key))
        XCTAssertTrue(SettingsIndex.find("liquid glass sidebar").contains { $0.id == SideGlass.key })

        let prefs = Preferences()
        let saved = prefs.sideGlass
        defer { prefs.sideGlass = saved }
        XCTAssertTrue(SettingsIndex.apply(SideGlass.key, true, to: prefs))
        XCTAssertTrue(prefs.sideGlass)
        XCTAssertEqual(SettingsIndex.values(prefs)["sidebar.glass.on"] as? Bool, true)
        XCTAssertFalse(SettingsIndex.apply(SideGlass.key, "on", to: prefs), "only a switch's value")
    }
}
