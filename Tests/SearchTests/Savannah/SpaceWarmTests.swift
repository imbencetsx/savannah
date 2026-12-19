import AppKit
import XCTest
@testable import Search

/// A space's page loaded while the pointer rests on its button (SpaceWarm),
/// and the quicker close-up of the column's rows.
@MainActor
final class SpaceWarmTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testTheTabASpaceOpensOnWakesAhead() {
        withSpaces(2) { browser in
            let other = browser.spaces[1].id
            let front = Tab(), behind = Tab()
            defer { front.close(); behind.close() }
            front.restore(url: URL(string: "https://example.com/front")!, title: "Front")
            behind.restore(url: URL(string: "https://example.com/behind")!, title: "Behind")
            browser.parked[other] = Parked(tabs: [behind, front], active: front.id)
            browser.warmSpace(other)
            XCTAssertFalse(front.asleep, "the page in front there woken")
            XCTAssertTrue(behind.asleep, "only that one")
        }
    }

    func testNothingIsMadeForASpaceWithNothingInFront() {
        withSpaces(2) { browser in
            let other = browser.spaces[1].id
            browser.parked[other] = Parked(tabs: [], active: nil)
            browser.warmSpace(other)
            XCTAssertNil(browser.blanksAhead[other], "no blank made ahead")
            XCTAssertEqual(browser.parked[other]?.tabs.count, 0)
        }
    }

    func testTheSpaceOnScreenIsLeftAlone() {
        withSpaces(1) { browser in
            let before = browser.tabs.map(\.id)
            browser.warmSpace(browser.spaceID)
            XCTAssertEqual(browser.tabs.map(\.id), before)
        }
    }

    func testRowsCloseUpQuickly() {
        let reduced = Motion.instant
        defer { Motion.instant = reduced }
        Motion.instant = false
        Motion.testReduceMotion = false
        defer { Motion.testReduceMotion = nil }
        XCTAssertNotNil(Motion.reflow)
        Motion.instant = true
        XCTAssertNil(Motion.reflow, "none with Reduce animations")
    }

    private func withSpaces(_ count: Int, _ body: (Browser) -> Void) {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let browser = Browser(record: WindowRecord())
        let oldUsesSpaces = browser.prefs.usesSpaces
        let oldSpaces = browser.spaces
        defer {
            browser.closeAll()
            browser.prefs.usesSpaces = oldUsesSpaces
            browser.spaces = oldSpaces
        }
        browser.prefs.usesSpaces = true
        let first = browser.spaceID
        browser.spaces = [Space(id: first, name: "First", colour: 1)]
            + (1..<max(1, count)).map { Space(id: UUID(), name: "Space \($0)", colour: 2) }
        browser.closeAll()
        browser.showRow([], active: nil, blank: true)
        body(browser)
    }
}
