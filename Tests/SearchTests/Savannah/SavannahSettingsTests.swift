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
