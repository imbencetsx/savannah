import XCTest
@testable import Search

/// Spaces as dots, plain: the dot pointed at grows most, its neighbours a
/// little, the rest not at all (SpaceDotsLook).
final class SpaceDotsLookTests: XCTestCase {
    func testThePointedDotGrowsMostAndItsNeighboursLess() {
        XCTAssertEqual(SpaceDotsLook.scale(3, pointed: nil), 1, "nothing pointed at: none grows")
        let scales = (0..<7).map { SpaceDotsLook.scale($0, pointed: 3) }
        XCTAssertEqual(scales[3], SpaceDotsLook.magnification[0])
        XCTAssertEqual(scales[2], scales[4], "the same on each side")
        XCTAssertGreaterThan(scales[3], scales[2])
        XCTAssertGreaterThan(scales[2], scales[1])
        XCTAssertGreaterThan(scales[1], 1)
        XCTAssertEqual(scales[0], 1)
        XCTAssertEqual(scales[6], 1)
    }
}
