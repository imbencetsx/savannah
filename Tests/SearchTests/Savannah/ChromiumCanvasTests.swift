import AppKit
import XCTest
@testable import Search

final class ChromiumCanvasTests: XCTestCase {
    func testDarkWindowGetsWebKitsDarkGround() {
        XCTAssertTrue(ChromiumCanvas.isDark(NSAppearance(named: .darkAqua)))
        XCTAssertEqual(ChromiumCanvas.colour(dark: true), ChromiumCanvas.dark)
    }

    func testLightWindowStaysWhite() {
        XCTAssertFalse(ChromiumCanvas.isDark(NSAppearance(named: .aqua)))
        XCTAssertFalse(ChromiumCanvas.isDark(nil))
        XCTAssertEqual(ChromiumCanvas.colour(dark: false), .white)
    }

    func testPlainPagesGetWhiteAtTheLeastSpecificity() {
        // Any background the page sets beats `:where(html)`.
        XCTAssertTrue(ChromiumCanvas.script.contains(":where(html){background-color:#fff}"))
    }

    func testPagesAreHeldDarkUntilTheirDocumentIsIn() {
        // Whitened only once loaded: at DOMContentLoaded a site's styles and
        // theme may still be on their way.
        XCTAssertTrue(ChromiumCanvas.script.contains("html{background:rgb(30,30,30)!important}"))
        XCTAssertFalse(ChromiumCanvas.script.contains("addEventListener('DOMContentLoaded', check)"))
    }
}
