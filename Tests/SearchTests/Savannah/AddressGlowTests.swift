import AppKit
import SwiftUI
import XCTest
@testable import Search

/// The address bar's loading glow (AddressGlow): a space's colours with
/// their whitened tints and a white glint; the window's own ink without.
@MainActor
final class AddressGlowTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testAPlainColourFlowsAsItsAccent() {
        let blue = Spaces.colours[1]
        let tones = AddressGlow.tones([blue], dark: true)
        let accent = AddressGlow.accent([blue], dark: true)!
        XCTAssertEqual(tones, [accent.base, accent.light, accent.base, accent.deep])
    }

    func testNoColourIsWhiteAndGreysOnDarkAndDarkOnLight() {
        let dark = AddressGlow.tones([], dark: true)
        XCTAssertEqual(dark.first, .white.opacity(0.95))
        XCTAssertTrue(dark.contains(Color(white: 0.45)), "greys among the white")
        XCTAssertEqual(AddressGlow.tones([], dark: false).last, .black.opacity(0.6))
    }

    func testWhitenedIsAboutHalfwayToWhite() {
        let tint = NSColor(AddressGlow.whitened(Color(red: 0, green: 0, blue: 0))).usingColorSpace(.sRGB)!
        XCTAssertEqual(tint.redComponent, 0.5, accuracy: 0.1, "lighter, but still its colour")
    }

    func testTheSpaceOnScreenGivesItsColours() {
        let browser = Browser(record: WindowRecord())
        defer { browser.closeAll() }
        _ = AddressGlow.colours(for: browser)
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

final class AddressGlowAccentTests: XCTestCase {
    /// A gradient glows in one accent, its middle, vivid enough to read.
    func testAGradientGlowsInOneVividAccent() {
        let pale = [Color(.sRGB, red: 0.85, green: 0.80, blue: 0.95), Color(.sRGB, red: 0.80, green: 0.90, blue: 0.95)]
        let accent = AddressGlow.accent(pale, dark: true)
        XCTAssertNotNil(accent)
        let c = NSColor(accent!.base).usingColorSpace(.sRGB)!
        let lab = OKLab(r: c.redComponent, g: c.greenComponent, b: c.blueComponent)
        XCTAssertGreaterThan(hypot(lab.a, lab.b), 0.04)
        // A deep colour still glows light on a dark window.
        let navy = AddressGlow.accent([Color(.sRGB, red: 0.05, green: 0.07, blue: 0.2)], dark: true)!
        let n = NSColor(navy.base).usingColorSpace(.sRGB)!
        XCTAssertGreaterThan(OKLab(r: n.redComponent, g: n.greenComponent, b: n.blueComponent).L, 0.8)
        XCTAssertNil(AddressGlow.accent([Color(white: 0.5)], dark: true))
        XCTAssertNil(AddressGlow.accent([], dark: false))
    }
}
