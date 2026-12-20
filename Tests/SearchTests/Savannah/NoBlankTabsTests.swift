import XCTest
@testable import Search

/// No blank tab comes back with a session (NoBlankTabs).
@MainActor
final class NoBlankTabsTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func setUp() {
        super.setUp()
        setenv("SEARCH_PROBE_NO_BLANK", "1", 1)
    }

    override func tearDown() {
        unsetenv("SEARCH_PROBE_NO_BLANK")
        super.tearDown()
    }

    func testABlankTabIsLeftOutUnlessItHalvesAPair() {
        let page = Tab()
        page.restore(url: URL(string: "https://one.example/")!, title: "one")
        let blank = Tab()
        let half = Tab()
        let other = Tab()
        other.restore(url: URL(string: "https://two.example/")!, title: "two")
        XCTAssertTrue(blank.isBlank)
        let pair = TabSplit(left: other.id, right: half.id)
        let kept = NoBlankTabs.kept([page, blank, other, half], splits: [pair]).map(\.id)
        XCTAssertEqual(kept, [page.id, other.id, half.id])
    }

    func testSearchsTestsKeepTheirBlankTab() {
        unsetenv("SEARCH_PROBE_NO_BLANK")
        XCTAssertFalse(NoBlankTabs.on, "under XCTest, unless asked")
        let blank = Tab()
        XCTAssertEqual(NoBlankTabs.kept([blank], splits: []).count, 1)
    }
}
