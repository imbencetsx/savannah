import AppKit
import XCTest
@testable import Search

/// The opening in the window's glass is measured again when the page moves
/// at its own size (GlassFollower), as when the sidebar changes sides.
@MainActor
final class GlassFollowsTests: XCTestCase {
    func testAMoveOfThePageOrWhatItSitsInIsTold() {
        let window = NSView(frame: NSRect(x: 0, y: 0, width: 1000, height: 700))
        let slot = NSView(frame: NSRect(x: 0, y: 0, width: 750, height: 700))
        let page = NSView(frame: slot.bounds)
        window.addSubview(slot); slot.addSubview(page)
        let follower = GlassFollower()
        var moves = 0
        follower.follow(page) { moves += 1 }
        slot.setFrameOrigin(NSPoint(x: 250, y: 0))
        XCTAssertEqual(moves, 1, "carried to the other side at its own size")
        page.setFrameOrigin(NSPoint(x: 4, y: 4))
        XCTAssertEqual(moves, 2)
        // Followed again, as after each cut: told once a move, not twice.
        follower.follow(page) { moves += 1 }
        slot.setFrameOrigin(.zero)
        XCTAssertEqual(moves, 3)
        follower.stop()
        slot.setFrameOrigin(NSPoint(x: 250, y: 0))
        XCTAssertEqual(moves, 3)
    }
}
