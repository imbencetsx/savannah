import AppKit
import XCTest
@testable import Search

/// What's New tells of savannah's own releases (SavannahNews), and its card
/// is due for a new one though savannah keeps Search's version number.
@MainActor
final class SavannahNewsTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testWhatsNewIsSavannahs() {
        XCTAssertEqual(WhatsNew.current?.version, SavannahNews.releases.first?.version)
        XCTAssertEqual(WhatsNew.latest?.version, SavannahNews.releases.first?.version)
        let words = SavannahNews.releases.flatMap { $0.lines + $0.highlights.flatMap { [$0.title, $0.text] } }
            + SavannahNews.notes.flatMap { [$0.headline] + $0.new + $0.better + $0.fixed }
            + SavannahNews.cardLines + [SavannahNews.cardTitle]
        for line in words { XCTAssertFalse(line.contains("Search"), line) }
    }

    func testEveryReleaseIsWhole() {
        XCTAssertEqual(SavannahNews.releases.map(\.version), SavannahNews.notes.map(\.version))
        for (a, b) in zip(SavannahNews.releases, SavannahNews.releases.dropFirst()) {
            XCTAssertTrue(WhatsNew.older(b.version, than: a.version), "\(b.version) before \(a.version)")
        }
        for release in SavannahNews.releases {
            XCTAssertEqual(WhatsNew.items(release).map(\.id), release.settings, release.version)
            XCTAssertTrue((1...6).contains(release.highlights.count), release.version)
            for item in release.highlights {
                XCTAssertNotNil(NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil), item.symbol)
            }
            XCTAssertNotEqual(SavannahNews.heading(release), BrowserBrand.name, "\(release.version) has its day")
            XCTAssertTrue(SavannahNews.heading(release).contains(", "), release.version)
        }
    }

    func testCardIsDueAfterSearchsWasSeen() throws {
        let store = try XCTUnwrap(UserDefaults(suiteName: "savannah-news-\(UUID().uuidString)"))
        let prefs = Shared.prefs
        let before = prefs.updateNote
        defer { prefs.updateNote = before }
        prefs.updateNote = true
        store.set("1.0.29", forKey: "whatsnew.seen")
        XCTAssertTrue(WhatsNew.due(prefs: prefs, welcoming: false, store: store, testing: false))
        XCTAssertTrue(WhatsNew.unopened(store))
        XCTAssertFalse(WhatsNew.due(prefs: prefs, welcoming: false, store: store, testing: false), "once")
    }
}
