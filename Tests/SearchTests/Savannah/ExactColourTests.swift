import XCTest
@testable import Search

final class ExactColourTests: XCTestCase {
    /// A picked near-black stays near-black: no band lifts it to grey.
    func testTheColourIsDrawnAsPicked() {
        let deep = SpaceGradient(colours: ["#0A0F1E", "#0A0F1E"], angle: 135, grain: false)
        let picked = OKLab(hex: "#0A0F1E")!
        for lab in deep.exact { XCTAssertEqual(lab.L, picked.L, accuracy: 0.001) }
        XCTAssertEqual(deep.exactStops().count, 24)
        XCTAssertEqual(ExactColour.scheme(for: .gradient(deep)), .dark)
        let pale = SpaceGradient(colours: ["#FFE8D0", "#FFE8D0"], angle: 135, grain: false)
        XCTAssertEqual(ExactColour.scheme(for: .gradient(pale)), .light)
        XCTAssertNil(ExactColour.scheme(for: nil))
        // On glass, Transparency says how much of it shows.
        XCTAssertEqual(ExactColour.tint(clear: 0), 1)
        XCTAssertEqual(ExactColour.tint(clear: 0.5), 0.65, accuracy: 0.001)
        XCTAssertEqual(ExactColour.tint(clear: 1), 0.3, accuracy: 0.001)
    }
}
