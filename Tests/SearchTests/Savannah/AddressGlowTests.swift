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

    func testAPlainColourFlowsWithItsTintAndAGlint() {
        let blue = Spaces.colours[1]
        let tones = AddressGlow.tones([blue], dark: true)
        XCTAssertEqual(tones.count, 3, "the colour, its tint, the glint")
        XCTAssertEqual(tones.first, blue)
        XCTAssertEqual(tones[1], AddressGlow.whitened(blue))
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

/// The pinned square you're on (PinGlow): its icon's colour as a light
/// along its foot, with a lighter tint of it and a white glint.
@MainActor
final class PinGlowTests: XCTestCase {
    func testThePinsLightIsItsIconsColourLightenedWithAGlint() {
        let red = Color(red: 1, green: 0, blue: 0)
        let tones = PinGlow.tones(red)
        XCTAssertEqual(tones.count, 3)
        XCTAssertEqual(tones.first, red)
        XCTAssertEqual(tones[1], AddressGlow.whitened(red))
    }

    func testThePinsGlassIsNoLongerTintedByItsIcon() {
        XCTAssertEqual(SideGlass.tint(.pinLive, favicon: nil, dark: true), .white.opacity(SideGlass.white(.pinLive, dark: true)))
    }
}

/// The pinned square's light runs round its whole edge (RimLight).
final class RimLightTests: XCTestCase {
    func testTheRingIsTheTonesTwiceClosed() {
        let ring = RimLight.ring([.red, .green])
        XCTAssertEqual(ring, [.red, .green, .red, .green, .red])
        XCTAssertEqual(RimLight.ring([]), [])
    }
}
