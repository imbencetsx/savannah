import SwiftUI
import XCTest
@testable import Search

/// Liquid Glass sidebar (SideGlass): a switch of its own, off unless turned
/// on, that counts only while the window is Liquid Glass with titles in the
/// column; the address bar and pins one clear glass, the one you're on slightly tinted.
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

    func testTheAddressAndPinsAreOneGlassAndTheChosenOneHasMoreBody() {
        XCTAssertTrue(SideGlass.clear(.address))
        XCTAssertEqual(SideGlass.clear(.pin), SideGlass.clear(.address), "the address bar and the pins: the same glass")
        XCTAssertTrue(SideGlass.clear(.pinHovered))
        XCTAssertFalse(SideGlass.clear(.pinLive), "the one you're on: the regular glass, slightly tinted")
        XCTAssertFalse(SideGlass.clear(.liveTab))
        for dark in [true, false] {
            XCTAssertEqual(SideGlass.white(.pin, dark: dark), 0, "only what you're on is tinted")
            XCTAssertEqual(SideGlass.white(.address, dark: dark), 0)
            XCTAssertGreaterThan(SideGlass.white(.liveTab, dark: dark), 0)
            XCTAssertLessThanOrEqual(SideGlass.white(.liveTab, dark: dark), 0.08, "a breath of white, no more")
            XCTAssertGreaterThan(SideGlass.favicon(dark: dark), 0.1, "the favourite you're on: its colour, to see at a glance")
            XCTAssertLessThanOrEqual(SideGlass.favicon(dark: dark), 0.2, "a slight tint: still glass, never vibrant")
        }
    }

    func testHoverKeepsTheSpaceHueAndIsPlainInAGreySpace() throws {
        let gradient = SpaceGradient(colours: ["#071622", "#001A33"])
        let blue = try XCTUnwrap(NSColor(SideGlass.hoverAccent(.gradient(gradient))).usingColorSpace(.sRGB))
        XCTAssertGreaterThan(blue.blueComponent, blue.redComponent + 0.2)
        XCTAssertEqual(SideGlass.hoverAccent(nil), SideGlass.neutralAccent, "no blue the space doesn't have")
        XCTAssertEqual(SideGlass.hoverAccent(.colour(0)), SideGlass.hoverAccent(nil))
    }

    func testHoverCardPositionsOnEitherSideAndStaysInsideTheWindow() {
        let bounds = CGRect(x: 0, y: 20, width: 900, height: 600)
        let left = CGRect(x: 10, y: 70, width: 200, height: 30)
        let right = CGRect(x: 690, y: 570, width: 200, height: 30)
        XCTAssertEqual(TabHoverCard.origin(row: left, bounds: bounds, height: 108), CGPoint(x: 220, y: 46))
        XCTAssertEqual(TabHoverCard.origin(row: right, bounds: bounds, height: 108), CGPoint(x: 416, y: 488))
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

    func testAFaviconGivesItsOwnColourAndAGreyOneNone() throws {
        func icon(_ colour: NSColor) -> NSImage {
            NSImage(size: NSSize(width: 32, height: 32), flipped: false) { rect in
                colour.setFill(); NSBezierPath(ovalIn: rect).fill(); return true
            }
        }
        let red = try XCTUnwrap(FaviconTint.measure(icon(.systemRed)))
        XCTAssertGreaterThan(red.redComponent, red.blueComponent + 0.2)
        XCTAssertNil(FaviconTint.measure(icon(NSColor(white: 0.5, alpha: 1))), "a grey mark has no colour to give")
        XCTAssertNil(FaviconTint.colour(of: nil))
    }
}
