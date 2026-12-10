import AppKit
import XCTest
@testable import Search

/// Copying as Dia does (Copying.swift): an address without its trackers,
/// a line that says so, the keys' hint a few times from a menu, and picked
/// tabs as a Markdown list.
@MainActor
final class CopyingTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func tearDown() {
        Store.settings.removeObject(forKey: CleanCopy.key)
        Store.settings.removeObject(forKey: CleanCopy.Hint.key)
        super.tearDown()
    }

    private let tracked = URL(string: "https://example.com/story?id=7&utm_source=news&fbclid=abc")!

    func testTrackersAreLeftOutUnlessTurnedOff() {
        XCTAssertTrue(CleanCopy.wanted, "on unless turned off")
        XCTAssertEqual(CleanCopy.link(tracked).absoluteString, "https://example.com/story?id=7")
        CleanCopy.wanted = false
        XCTAssertEqual(CleanCopy.link(tracked), tracked)
    }

    func testTheLineSaysWhenSomethingWasLeftOut() {
        let plain = URL(string: "https://example.com/story?id=7")!
        XCTAssertEqual(CleanCopy.said(original: plain, copied: plain, fromMenu: false), "Copied current URL!")
        XCTAssertEqual(CleanCopy.said(original: tracked, copied: CleanCopy.link(tracked), fromMenu: false),
                       "Copied a clean link, without trackers")
    }

    func testTheKeysHintComesAFewTimesFromAMenuThenStops() {
        let plain = URL(string: "https://example.com/")!
        let fromMenu = (0..<5).map { _ in CleanCopy.said(original: plain, copied: plain, fromMenu: true) }
        XCTAssertEqual(fromMenu.filter { $0.contains("⇧⌘C") }.count, CleanCopy.Hint.times)
        XCTAssertFalse(fromMenu.last!.contains("⇧⌘C"))
    }

    func testTheKeysThemselvesGetNoHint() {
        let plain = URL(string: "https://example.com/")!
        XCTAssertFalse(CleanCopy.said(original: plain, copied: plain, fromMenu: false).contains("⇧⌘C"))
        XCTAssertEqual(Store.settings.integer(forKey: CleanCopy.Hint.key), 0, "the hint's count untouched")
    }

    func testPickedTabsCopyAsAMarkdownListWithoutTrackers() {
        let browser = Browser(record: WindowRecord())
        defer { browser.closeAll() }
        let one = browser.benchOpen(tracked)
        one.name = "A story"
        let two = browser.benchOpen(URL(string: "https://example.org/a)b?keep=(1)&utm_medium=examples#end")!)
        two.name = "Home [draft]"
        XCTAssertEqual(Browser.markdownList([one, two], cleaning: true),
                       "- [A story](https://example.com/story?id=7)\n- [Home \\[draft\\]](<https://example.org/a)b?keep=(1)#end>)")
    }
}
