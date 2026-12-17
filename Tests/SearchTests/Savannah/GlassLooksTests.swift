import XCTest
@testable import Search

final class GlassLooksTests: XCTestCase {
    func testEachLookIsKnownAgain() {
        for look in GlassLook.allCases {
            XCTAssertEqual(GlassLook.of(look.tune), look, look.title)
        }
    }

    func testMacIsTheGlassUntouched() {
        XCTAssertEqual(GlassLook.mac.tune, .standard)
    }

    func testSmokyIsFrostedGreyAndMostlyItsColour() {
        let smoky = GlassLook.smoky.tune
        XCTAssertEqual(smoky.blur, 2)
        XCTAssertLessThan(smoky.saturation, 0.5)
        XCTAssertEqual(smoky.tintAmount, 1)
        XCTAssertNotNil(GlassTune.colour(hex: smoky.tint))
    }

    func testAKnobMovedIsNoLongerALook() {
        var tune = GlassLook.smoky.tune
        tune.blur = 1.2
        XCTAssertNil(GlassLook.of(tune))
    }

    func testSmokyMatchesEquivalentTintWithoutHash() {
        var tune = GlassLook.smoky.tune
        tune.tint = "2b2925"
        XCTAssertEqual(GlassLook.of(tune), .smoky)
    }

    func testColourDoesntMatterWithNoneOfIt() {
        var tune = GlassLook.frosted.tune
        tune.tint = "#FF0000"
        XCTAssertEqual(GlassLook.of(tune), .frosted)
    }
}
