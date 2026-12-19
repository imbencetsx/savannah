import XCTest
@testable import Search

/// Settings as Ardia has its own (SettingsLook.swift): the Glass group after
/// Light and dark, every glass row in it, and the pictures that pick the
/// glass and the tab's highlight setting what the rows they stand for did.
@MainActor
final class SettingsLookTests: XCTestCase {
    // A world of its own: these turn the glass and the tab's highlight
    // over, which other tests running beside them read.
    override class func setUp() {
        setenv("SEARCH_PROBE", "settings-look-\(getpid())", 1)
        super.setUp()
    }

    func testGlassComesRightAfterLightAndDark() {
        let ids = SettingsIndex.groups(of: .appearance).map(\.id)
        let theme = ids.firstIndex(of: "theme")
        XCTAssertNotNil(theme)
        XCTAssertEqual(ids.firstIndex(of: "glass"), theme.map { $0 + 1 }, "\(ids)")
        XCTAssertEqual(SettingsIndex.groups.filter { $0.id == "glass" }.count, 1)
    }

    func testEveryGlassRowIsInTheGlassGroup() {
        for id in ["window.glass", "window.glass.style", "window.glass.clear", "window.glass.grain",
                   "window.glass.tuning", ArdiaGlass.key, SideGlass.key, SideGlass.tintKey, "tabs.liquid.pins"] {
            XCTAssertEqual(SettingsIndex.item(id)?.group, "glass", id)
        }
        XCTAssertNil(SettingsIndex.item("tabs.liquid.pins")?.within, "a row of its own now")
        XCTAssertEqual(SettingsIndex.item("tabs.liquid.pins")?.parent, "tabs.liquid")
    }

    func testRowsAPicturePicksAreFoundStill() {
        for id in ["window.glass", "window.glass.style", ArdiaGlass.key, "tabs.liquid", TabGlow.key] {
            let item = SettingsIndex.item(id)
            XCTAssertEqual(item?.findOnly, true, id)
            XCTAssertFalse(SettingsIndex.items(in: item?.group ?? "").contains { $0.id == id }, id)
        }
        XCTAssertTrue(SettingsIndex.find("smoky glass").contains { $0.id == ArdiaGlass.key })
        XCTAssertTrue(SettingsIndex.find("glowing").contains { $0.id == TabGlow.key })
    }

    func testTheGlassPicturesSetTheGlass() {
        let prefs = Shared.prefs
        let glass = prefs.glass, style = prefs.glassStyle, smoky = Store.settings.object(forKey: ArdiaGlass.key)
        defer {
            prefs.glass = glass
            prefs.glassStyle = style
            if let smoky { Store.settings.set(smoky, forKey: ArdiaGlass.key) } else { Store.settings.removeObject(forKey: ArdiaGlass.key) }
        }
        for choice in GlassChoice.offered {
            choice.choose(prefs)
            XCTAssertEqual(GlassChoice.current(prefs), choice, choice.rawValue)
        }
        GlassChoice.off.choose(prefs)
        XCTAssertFalse(prefs.glass)
        GlassChoice.frosted.choose(prefs)
        XCTAssertTrue(prefs.glass)
        XCTAssertFalse(ArdiaGlass.wanted)
        XCTAssertEqual(prefs.glassStyle, .frosted)
    }

    func testTheHighlightPicturesSetTheTab() {
        let prefs = Shared.prefs
        let liquid = prefs.liquidTabs, glow = Store.settings.object(forKey: TabGlow.key)
        defer {
            prefs.liquidTabs = liquid
            if let glow { Store.settings.set(glow, forKey: TabGlow.key) } else { Store.settings.removeObject(forKey: TabGlow.key) }
        }
        for highlight in TabHighlight.offered {
            highlight.choose(prefs)
            XCTAssertEqual(TabHighlight.current(prefs), highlight, highlight.rawValue)
        }
        TabHighlight.grey.choose(prefs)
        XCTAssertFalse(TabGlow.wanted)
        XCTAssertFalse(prefs.liquidTabs)
    }

    func testNoSignUpToSearchsLists() {
        XCTAssertNil(SettingsIndex.group("news"))
        XCTAssertNil(SettingsIndex.item("news.updates"))
        XCTAssertNil(SettingsIndex.item("news.iphone"))
        XCTAssertFalse(IPhoneAsk.on, "the card and the welcome leave it out too")
    }
}
