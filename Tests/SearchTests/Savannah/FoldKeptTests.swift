import AppKit
import XCTest
@testable import Search

/// A folded folder or group keeps in sight the pages you went to while it
/// was folded, as Ardia's does (shown_tabs.rs; ArdiaFolder's foldShown).
@MainActor
final class FoldKeptTests: XCTestCase {
    private var browsers: [Browser] = []
    private var restore: (() -> Void)?

    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func tearDown() async throws {
        for browser in browsers {
            browser.closeAll()
            Session.write(now: true, space: browser.spaceID, Session.Shape(tabs: [], active: 0))
        }
        browsers.removeAll()
        restore?()
        try await super.tearDown()
    }

    private func makeBrowser() -> Browser {
        _ = NSApplication.shared
        let prefs = Shared.prefs
        let previous = (prefs.sidebar, prefs.usesTabGroups, TabGlow.wanted)
        restore = { (prefs.sidebar, prefs.usesTabGroups, TabGlow.wanted) = previous }
        let browser = Browser(record: WindowRecord())
        browsers.append(browser)
        browser.prefs.sidebar = true
        browser.prefs.usesTabGroups = true
        TabGlow.wanted = true
        for word in ["one", "two", "three", "four"] {
            if browser.tabs.last?.isBlank == false { browser.newTab() }
            browser.tabs.last?.restore(url: URL(string: "https://\(word).example/")!, title: word)
        }
        return browser
    }

    /// The pins drawn inside a folded folder: the one shown and the kept.
    func testAFoldedFolderDrawsTheKeptPins() {
        let folder = PinFolder(id: UUID(), name: "chess")
        var folded = folder
        folded.collapsed = true
        let (a, b, c) = (UUID(), UUID(), UUID())
        let pins: [(id: UUID, folder: UUID?)] = [(a, folder.id), (b, folder.id), (c, folder.id)]
        func drawn(_ showing: UUID?, _ kept: Set<UUID>) -> [UUID] {
            PinTree.lines(pins: pins, folders: [folded], showing: showing, kept: kept).compactMap {
                if case .pin(let id, _) = $0 { return id } else { return nil }
            }
        }
        XCTAssertEqual(drawn(a, []), [a])
        XCTAssertEqual(drawn(c, [a]), [a, c])
        XCTAssertEqual(drawn(nil, []), [])
    }

    /// The bug: on a page in a folded group, a new tab took that page out of
    /// the column. It stays until the group's heading is pressed.
    func testThePageYouLeftStaysInTheFoldedGroup() {
        let browser = makeBrowser()
        let tabs = Array(browser.tabs.suffix(4))
        let (one, two, three, four) = (tabs[0], tabs[1], tabs[2], tabs[3])
        let group = browser.addTabGroup(containing: one)
        browser.editingGroupID = nil
        browser.move(two, toGroup: group)
        browser.select(one)
        browser.toggleTabGroup(group)
        func now() -> TabGroup { browser.tabGroups.first { $0.id == group }! }
        XCTAssertTrue(now().collapsed)
        XCTAssertEqual(browser.visibleTabs(in: now()).map(\.id), [one.id], "folded over the page in front: shown")

        browser.select(two, unfoldGroup: false)
        XCTAssertEqual(Set(browser.visibleTabs(in: now()).map(\.id)), [one.id, two.id], "both gone to while folded")
        browser.select(three, unfoldGroup: false)
        XCTAssertEqual(Set(browser.visibleTabs(in: now()).map(\.id)), [one.id, two.id], "left, still in sight")

        browser.pressTabGroup(now())
        let after = browser.tabGroups.first { $0.id == group }!
        XCTAssertTrue(after.collapsed, "the press put the pages away, not the fold")
        XCTAssertEqual(browser.visibleTabs(in: after).map(\.id), [])

        browser.pressTabGroup(after)
        XCTAssertFalse(browser.tabGroups.first { $0.id == group }!.collapsed, "the next press opens it")
        browser.toggleTabGroup(group)
        XCTAssertEqual(browser.visibleTabs(in: browser.tabGroups.first { $0.id == group }!).map(\.id), [], "folded afresh: nothing kept")
        _ = four
    }

    /// Without Ardia's look, Search's: the folded group shows the page in front alone.
    func testWithoutArdiasLookOnlyThePageInFront() {
        let browser = makeBrowser()
        TabGlow.wanted = false
        let tabs = Array(browser.tabs.suffix(3))
        let group = browser.addTabGroup(containing: tabs[0])
        browser.editingGroupID = nil
        browser.move(tabs[1], toGroup: group)
        browser.select(tabs[0])
        browser.toggleTabGroup(group)
        browser.select(tabs[1], unfoldGroup: false)
        browser.select(tabs[2], unfoldGroup: false)
        XCTAssertEqual(browser.visibleTabs(in: browser.tabGroups.first { $0.id == group }!).map(\.id), [])
    }
}
