import XCTest
@testable import Search

/// Savannah's part of Settings' index (SavannahSettings): its rows woven in
/// beside Search's, and Search's words under savannah's name.
@MainActor
final class SavannahSettingsTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testIndexedBooleanControlsReadBackTheirValues() {
        let prefs = Shared.prefs
        let keys = [AddressGlow.key, WelcomeStyle.key, CleanCopy.key, SelectionSearch.key, GroupsAmongTabs.key]
        for key in keys {
            let before = Store.settings.object(forKey: key)
            defer {
                if let before { Store.settings.set(before, forKey: key) }
                else { Store.settings.removeObject(forKey: key) }
            }
            XCTAssertEqual(SettingsIndex.item(key)?.keys, [key])
            XCTAssertTrue(SavannahSettingsControl.draws(key))
            for on in [true, false] {
                XCTAssertTrue(SettingsIndex.apply(key, on, to: prefs), key)
                XCTAssertEqual(SettingsIndex.values(prefs)[key] as? Bool, on, key)
                if key == WelcomeStyle.key { XCTAssertEqual(WelcomeStyle.plain, !on) }
            }
        }
    }

    func testTheAppIsCalledByItsName() {
        let name = BrowserBrand.name
        XCTAssertEqual(SavannahSettings.named("Make Search open email links"), "Make \(name) open email links")
        XCTAssertEqual(SavannahSettings.named("Delete Search's data from iCloud"), "Delete \(name)'s data from iCloud")
        XCTAssertEqual(SavannahSettings.named("Ask before ⌘Q or Quit Search closes the browser"),
                       "Ask before ⌘Q or Quit \(name) closes the browser")
    }

    func testSearchingAndPathsKeepTheirWord() {
        for kept in ["Search with", "Search a site from the address field",
                     "Search for iPhone beta", "in Application Support/Search/Scripts",
                     "claude mcp add search -- /path/to/Search/search-mcp", "Searching", "Research"] {
            XCTAssertEqual(SavannahSettings.named(kept), kept)
        }
    }

    func testSavannahsRowsSitBesideSearchs() throws {
        let ids = SettingsIndex.items.map(\.id)
        let grain = try XCTUnwrap(ids.firstIndex(of: "window.glass.grain"))
        let tuning = try XCTUnwrap(ids.firstIndex(of: "window.glass.tuning"))
        XCTAssertEqual(tuning, grain + 1, "Glass tuning right after Grain")
        let pins = try XCTUnwrap(ids.firstIndex(of: "tabs.liquid.pins"))
        let sizing = try XCTUnwrap(ids.firstIndex(of: "sidebar.sizing"))
        let glass = try XCTUnwrap(ids.firstIndex(of: SideGlass.key))
        XCTAssertEqual(glass, pins + 1, "Liquid Glass sidebar right after Glass on pinned squares")
        let tint = try XCTUnwrap(ids.firstIndex(of: SideGlass.tintKey))
        XCTAssertEqual(tint, glass + 1, "then its Glass tint")
        XCTAssertEqual(sizing, tint + 1, "then Sidebar sizing")
        XCTAssertNotNil(SettingsIndex.group("spoof"))
        XCTAssertFalse(SettingsIndex.find("spoof").isEmpty, "the find field reaches Spoof Mode")
    }

    func testOnlySavannahsRowsAreOurs() throws {
        XCTAssertTrue(SavannahSettings.isOurs(try XCTUnwrap(SettingsIndex.item("sidebar.sizing"))))
        XCTAssertTrue(SavannahSettings.isOurs(try XCTUnwrap(SettingsIndex.item("spoof.sites"))))
        XCTAssertFalse(SavannahSettings.isOurs(try XCTUnwrap(SettingsIndex.item("window.glass.grain"))))
    }

    func testSearchsRowsReadUnderTheName() throws {
        let row = try XCTUnwrap(SettingsIndex.item("mail.default"))
        XCTAssertEqual(row.title, "Make \(BrowserBrand.name) open email links")
        XCTAssertLessThanOrEqual(try XCTUnwrap(SettingsIndex.item("launcher.little")).detail.count, 90)
    }

    // A rewording keyed to Search's words: while they are Search's
    // words, savannah's take their place.
    func testRewordedRowsSaySavannahsWords() throws {
        XCTAssertEqual(try XCTUnwrap(SettingsIndex.item("tabs.newAfterLast")).title, "Closing the last tab")
        XCTAssertTrue(try XCTUnwrap(SettingsIndex.item("window.glass.clear")).detail.hasPrefix("Adjusts how much"))
    }
}

/// Round 10: Settings in a narrow tab, and the split line's room.
final class SettingsFitTests: XCTestCase {
    func testANarrowTabHasTheSectionsInAMenu() {
        XCTAssertTrue(SettingsFit.railFits(720))
        XCTAssertTrue(SettingsFit.railFits(SettingsFit.leastTabbed))
        XCTAssertFalse(SettingsFit.railFits(190), "a 440 sidebar in a 640 window")
        XCTAssertTrue(SettingsFit.railFits(0), "unmeasured yet: as before")
        XCTAssertFalse(SettingsFit.menuBesideFind(190), "the field under the menu")
        XCTAssertTrue(SettingsFit.menuBesideFind(500))
        XCTAssertTrue(SettingsFit.compactRows(192), "Round 11: controls under the words")
        XCTAssertFalse(SettingsFit.compactRows(0), "unmeasured yet: as before")
        XCTAssertFalse(SettingsFit.compactRows(600))
    }

    func testANarrowSplitLineShowsTheMarkAlone() {
        // A 120-point column's line, two pages: no room for a title.
        XCTAssertLessThan(SplitLine.titleRoom(104, count: 2, mark: 16), Metrics.tabTitleRoom)
        // A 300-point one has it.
        XCTAssertGreaterThanOrEqual(SplitLine.titleRoom(284, count: 2, mark: 16), Metrics.tabTitleRoom)
        // A bigger mark takes from the title.
        XCTAssertLessThan(SplitLine.titleRoom(200, count: 2, mark: 22), SplitLine.titleRoom(200, count: 2, mark: 16))
    }
}

/// Round 12: Settings' pictures wrap, and a narrow field keeps its parts.
final class NarrowLayoutTests: XCTestCase {
    func testPicturesWrapOnlyWhereTheyDontFit() {
        let tiles: [CGFloat] = [82, 82, 82, 82]
        XCTAssertEqual(WrapLayout.lines(tiles, room: 400, spacing: 14), [[0, 1, 2, 3]], "one line, as an HStack")
        XCTAssertEqual(WrapLayout.lines(tiles, room: 200, spacing: 14), [[0, 1], [2, 3]])
        XCTAssertEqual(WrapLayout.lines(tiles, room: 60, spacing: 14), [[0], [1], [2], [3]], "never an empty line")
    }

    func testSettingsRowsStackBelowFiveHundred() {
        XCTAssertTrue(SettingsFit.compactRows(420), "Sol's 420-point Appearance")
        XCTAssertFalse(SettingsFit.compactRows(560))
    }

    func testANarrowBlankFieldIsTight() {
        XCTAssertTrue(OasisOmnibox.tight(OasisOmnibox.fieldWidth(in: 192)))
        XCTAssertFalse(OasisOmnibox.tight(OasisOmnibox.fieldWidth(in: 640)))
    }
}
