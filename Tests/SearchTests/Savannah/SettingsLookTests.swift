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

    func testGlassIsAPageOfItsOwn() {
        XCTAssertEqual(SettingsIndex.groups(of: .glass).map(\.id).first, "glass")
        XCTAssertFalse(SettingsIndex.groups(of: .appearance).contains { $0.id == "glass" })
        XCTAssertEqual(SettingsIndex.groups.filter { $0.id == "glass" }.count, 1)
        let first = SettingsPanel.Page.blocks[0]
        XCTAssertEqual(first.firstIndex(of: .glass), first.firstIndex(of: .appearance).map { $0 + 1 })
        XCTAssertEqual(SettingsIndex.item("window.glass.clear")?.page, .glass)
    }

    /// Chosen for a space, Smoky or not is that space's alone.
    func testEachSpaceKeepsItsOwnGlass() {
        let prefs = Shared.prefs
        let (glass, style, wanted) = (prefs.glass, prefs.glassStyle, ArdiaGlass.wanted)
        let (one, two) = (UUID(), UUID())
        defer {
            prefs.glass = glass; prefs.glassStyle = style; ArdiaGlass.wanted = wanted
            SpaceGlass.shared.forgetRemoved(keeping: [])
        }
        GlassChoice.smoky.choose(prefs, space: one)
        GlassChoice.frosted.choose(prefs, space: two)
        XCTAssertEqual(GlassChoice.current(prefs, space: one), .smoky)
        XCTAssertEqual(GlassChoice.current(prefs, space: two), .frosted)
        GlassChoice.smoky.choose(prefs, space: two)
        GlassChoice.frosted.choose(prefs, space: one)
        XCTAssertEqual(GlassChoice.current(prefs, space: one), .frosted)
        XCTAssertEqual(GlassChoice.current(prefs, space: two), .smoky)
        XCTAssertEqual(ArdiaGlass.wanted, wanted, "the default for other spaces stays")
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
