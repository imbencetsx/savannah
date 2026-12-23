import SwiftUI
import XCTest
@testable import Search

/// The downloads button's card (RecentDownloads): where it stands by its
/// button, what its rows say, and what the button and ⇧⌘J each open.
@MainActor
final class RecentDownloadsTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    private let room = CGSize(width: 1100, height: 700)

    func testItStandsOverTheButtonAndPointsAtIt() {
        let button = CGRect(x: 862, y: 664, width: 26, height: 26)
        let spot = RecentDownloads.spot(button: button, room: room, height: 240)
        XCTAssertTrue(spot.above)
        XCTAssertEqual(spot.origin.x + spot.tip, button.midX, accuracy: 0.01)
        XCTAssertLessThanOrEqual(spot.origin.y + 240, button.minY)
        XCTAssertGreaterThanOrEqual(spot.origin.x, RecentDownloads.side)
    }

    func testItStaysInTheWindowAndItsPointOnTheStraight() {
        for x in stride(from: CGFloat(0), through: room.width - 26, by: 13) {
            for y in [CGFloat(10), 664] {
                let spot = RecentDownloads.spot(button: CGRect(x: x, y: y, width: 26, height: 26), room: room, height: 240)
                XCTAssertGreaterThanOrEqual(spot.origin.x, RecentDownloads.side)
                XCTAssertLessThanOrEqual(spot.origin.x + RecentDownloads.width, room.width - RecentDownloads.side)
                XCTAssertGreaterThanOrEqual(spot.tip, RecentDownloads.corner + RecentDownloads.pointHalf)
                XCTAssertLessThanOrEqual(spot.tip, RecentDownloads.width - RecentDownloads.corner - RecentDownloads.pointHalf)
                XCTAssertEqual(spot.above, y > room.height / 2)
            }
        }
    }

    func testTheOutlineReachesTheTip() {
        let box = CGRect(x: 0, y: 0, width: RecentDownloads.width, height: 200)
        XCTAssertEqual(RecentDownloads.Outline(tip: 150, above: true).path(in: box).boundingRect.maxY, 200, accuracy: 0.5)
        XCTAssertTrue(RecentDownloads.Outline(tip: 150, above: true).path(in: box).contains(CGPoint(x: 150, y: 197)))
        XCTAssertFalse(RecentDownloads.Outline(tip: 150, above: true).path(in: box).contains(CGPoint(x: 60, y: 197)))
        XCTAssertTrue(RecentDownloads.Outline(tip: 150, above: false).path(in: box).contains(CGPoint(x: 150, y: 3)))
    }

    func testWhatTheRowsSay() {
        XCTAssertEqual(RecentDownloads.said(size: 11_000_000, when: "2 min. ago", from: "github.com"), "11 MB · 2 min. ago · github.com")
        XCTAssertEqual(RecentDownloads.said(size: nil, when: "now", from: ""), "now")
        XCTAssertEqual(RecentDownloads.progress(fraction: 0.429, done: 4_000_000, of: 11_000_000), "42% · 4 MB of 11 MB")
        XCTAssertEqual(RecentDownloads.progress(fraction: nil, done: 4_000_000, of: 0), "4 MB")
        XCTAssertEqual(RecentDownloads.when(Date()), "just now")
        XCTAssertNotEqual(RecentDownloads.when(Date(timeIntervalSinceNow: -300)), "just now")
    }

    func testRunningOnesTakeTheFinishedOnesRoom() {
        XCTAssertEqual(RecentDownloads.listed(coming: 0), RecentDownloads.most)
        XCTAssertEqual(RecentDownloads.listed(coming: 2), RecentDownloads.most - 2)
        XCTAssertEqual(RecentDownloads.listed(coming: 9), 1)
    }

    func testTheButtonOpensTheCardAndTheKeyTheWholeList() {
        let browser = Browser(record: WindowRecord())
        let before = browser.prefs.downloadsOpening
        defer { browser.prefs.downloadsOpening = before; browser.closeAll() }
        browser.prefs.downloadsOpening = .recent
        browser.showDownloads(toggles: true)
        XCTAssertTrue(browser.downloadsHanging)
        XCTAssertFalse(browser.hoarding)
        browser.showDownloads(toggles: true)
        XCTAssertFalse(browser.downloadsHanging)
        browser.showDownloads()
        XCTAssertTrue(browser.hoarding)
        XCTAssertFalse(browser.downloadsHanging)
    }

    func testSavannahStartsWithIt() {
        XCTAssertEqual(SavannahDefaults.always["downloads.open"] as? String, DownloadsOpening.recent.rawValue)
        XCTAssertEqual(SavannahDefaults.always["downloads.button"] as? Bool, true)
        XCTAssertTrue(SavannahDefaults.registered(testing: true).isEmpty)
    }
}
