import XCTest
import SwiftUI
@testable import Search

@MainActor
final class FullScreenWashTests: XCTestCase {
    func testFullScreenOnGlassWearsTheColourAsTheGlassDoes() {
        // At Transparency one the glass keeps the least colour; the ground in
        // full screen keeps as little.
        XCTAssertEqual(ExactColour.tint(clear: 1), ExactColour.leastTint, accuracy: 0.0001)
        XCTAssertEqual(ExactColour.tint(clear: 0), 1, accuracy: 0.0001)
        XCTAssertEqual(EnvironmentValues().washAmount, 1)
    }
}
