import AppKit
import SwiftUI
import XCTest
@testable import Search

/// The address bar's loading glow (AddressGlow): the accent colour's shades,
/// with a white glint to be seen moving.
@MainActor
final class AddressGlowTests: XCTestCase {
    func testAPlainColourFlowsWithAGlintAndBackToItself() {
        let blue = Spaces.colours[1]
        let tones = AddressGlow.tones([blue])
        XCTAssertEqual(tones.count, 3, "the colour, the glint, the colour again")
        XCTAssertEqual(tones.first, blue)
        XCTAssertEqual(tones.last, blue)
    }

    func testTheAccentComesInThreeShadesAroundItself() {
        let shades = AddressGlow.accent(.systemRed)
        XCTAssertEqual(shades.count, 3)
        XCTAssertEqual(shades[1], Color(nsColor: NSColor.systemRed.usingColorSpace(.sRGB)!))
        XCTAssertEqual(AddressGlow.tones(shades).count, 4, "the shades and the glint")
    }

    func testNoColoursTakesTheAccent() {
        XCTAssertEqual(AddressGlow.tones([]).count, 4)
    }
}

/// How far the glow reaches while a page loads (LoadProgress): a trickle
/// that is seen to move and slows, never reaching the end on its own.
@MainActor
final class LoadProgressTests: XCTestCase {
    func testTheTrickleStartsAtASliverAndKeepsShortOfTheEnd() {
        XCTAssertEqual(LoadProgress.trickle(after: 0), 0.08, accuracy: 0.001)
        XCTAssertGreaterThan(LoadProgress.trickle(after: 1), 0.25, "seen to move within a second")
        XCTAssertLessThan(LoadProgress.trickle(after: 600), 0.91, "only the page finishing takes it to the end")
    }

    func testTheTrickleOnlyGoesForward() {
        let steps = stride(from: 0.0, through: 20, by: 0.5).map(LoadProgress.trickle(after:))
        XCTAssertEqual(steps, steps.sorted())
    }
}
