import AppKit
import SwiftUI
import XCTest
@testable import Search

/// Idea 1317: ⌘S on a glass window. The column keeps the glass it sat on
/// while it leaves, its own pane over the page that already has its room,
/// and takes the folded column's opaque ground only once it has gone: it
/// snapped to a flat colour mid-slide, and the white page showed through it
/// while the page was waited for.
@MainActor
final class FoldGlassTests: XCTestCase {
    private var browser: Browser?
    private var restore: (() -> Void)?

    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func tearDown() async throws {
        browser?.closeAll()
        restore?()
        try await super.tearDown()
    }

    func testTheColumnKeepsTheGlassUntilItHasGone() async throws {
        _ = NSApplication.shared
        let prefs = Shared.prefs
        let previous = (prefs.glass, prefs.glassStyle, prefs.tabsLayout, prefs.sideHides) // [savannah]
        restore = { (prefs.glass, prefs.glassStyle, prefs.tabsLayout, prefs.sideHides) = previous } // [savannah]
        prefs.tabsLayout = .left
        prefs.sideHides = false
        prefs.glass = true
        prefs.glassStyle = .frosted // [savannah]
        let browser = Browser(record: WindowRecord())
        self.browser = browser
        browser.folded = false
        XCTAssertTrue(browser.glassUnder)
        XCTAssertFalse(browser.columnGround, "at rest on glass: no ground of its own")

        browser.toggleFold()
        XCTAssertTrue(browser.folded)
        XCTAssertTrue(browser.columnGlass, "leaving: the glass comes along")
        XCTAssertFalse(browser.columnGround, "leaving: no opaque ground mid-slide")

        try await Task.sleep(for: .seconds(Motion.columnAway + 0.4))
        XCTAssertFalse(browser.columnGlass)
        XCTAssertTrue(browser.columnGround, "gone: the folded column's own ground, for when it comes out over the page")

        // Out over the page: opaque, as before.
        browser.toggleFold()
        XCTAssertFalse(browser.folded)
        XCTAssertFalse(browser.columnGlass)
        XCTAssertFalse(browser.columnGround)

        // Pressed twice at once: the second calls it off, the column stays.
        browser.toggleFold()
        browser.peek(true)
        XCTAssertFalse(browser.columnGlass, "a peek is the opaque folded column, as before")

        // Without glass, nothing changes.
        prefs.glass = false
        browser.peeking = false
        browser.folded = false
        browser.toggleFold()
        XCTAssertFalse(browser.columnGlass)
        XCTAssertTrue(browser.columnGround)
    }

    func testFoldedLiquidGlassStaysOnTheSidebarThroughAPeek() throws { // [savannah]
        // [savannah] begin
        guard GlassStyle.liquidAvailable else { throw XCTSkip("Liquid Glass requires macOS 26") }
        _ = NSApplication.shared
        let prefs = Shared.prefs
        let previous = (prefs.glass, prefs.glassStyle, prefs.tabsLayout)
        restore = { (prefs.glass, prefs.glassStyle, prefs.tabsLayout) = previous }
        prefs.glass = true
        prefs.glassStyle = .liquid
        prefs.tabsLayout = .left
        let browser = Browser(record: WindowRecord())
        self.browser = browser
        browser.folded = true
        // [savannah] end

        // [savannah] begin
        for peeking in [false, true, false] {
            browser.peek(peeking)
            XCTAssertTrue(browser.foldedColumnGlass)
            XCTAssertFalse(browser.columnGround)
        }
        // [savannah] end

        // [savannah] begin
        prefs.glassStyle = .frosted
        XCTAssertFalse(browser.foldedColumnGlass)
        XCTAssertTrue(browser.columnGround)
    }
        // [savannah] end
}
