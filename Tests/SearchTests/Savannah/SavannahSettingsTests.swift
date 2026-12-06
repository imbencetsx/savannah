import XCTest
@testable import Search

/// Savannah's part of Settings' index (SavannahSettings): its rows woven in
/// beside Search's, and Search's words under savannah's name.
@MainActor
final class SavannahSettingsTests: XCTestCase {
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
        XCTAssertEqual(sizing, pins + 1, "Sidebar sizing right after Glass on pinned squares")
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
