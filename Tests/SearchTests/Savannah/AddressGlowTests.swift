import SwiftUI
import XCTest
@testable import Search

/// The address bar's loading glow (AddressGlow): the space's colours, with a
/// white glint to be seen moving, and savannah's own without a colour.
@MainActor
final class AddressGlowTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testAPlainColourFlowsWithAGlintAndBackToItself() {
        let blue = Spaces.colours[1]
        let tones = AddressGlow.tones([blue])
        XCTAssertEqual(tones.count, 3, "the colour, the glint, the colour again")
        XCTAssertEqual(tones.first, blue)
        XCTAssertEqual(tones.last, blue)
    }

    func testAGradientKeepsItsColoursAndNoneTakesSavannahs() {
        XCTAssertEqual(AddressGlow.tones(AddressGlow.own).count, AddressGlow.own.count + 1)
        XCTAssertEqual(AddressGlow.tones([]).count, AddressGlow.own.count + 1)
    }

    func testTheSpaceOnScreenGivesItsColours() {
        let browser = Browser(record: WindowRecord())
        defer { browser.closeAll() }
        XCTAssertFalse(AddressGlow.colours(for: browser).isEmpty)
    }
}
