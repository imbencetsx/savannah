import SwiftUI
import XCTest
@testable import Search

/// The welcome's stage (WelcomeStage.swift): the evening's lights until a
/// colour is picked, then that colour's; lights that drift without leaving
/// the stage; a title set down in order.
@MainActor
final class WelcomeStageTests: XCTestCase {
    func testTheEveningUntilAColourIsPicked() {
        XCTAssertEqual(WelcomeBackdrop.lights([]), WelcomeBackdrop.evening)
        let blue = Spaces.colours[1]
        let lights = WelcomeBackdrop.lights([blue])
        XCTAssertEqual(lights.count, 5)
        XCTAssertEqual(lights.first, blue)
        XCTAssertTrue(lights.contains(AddressGlow.whitened(blue)), "with a lighter tint of itself")
    }

    func testTheLightsDriftButStayOnTheStage() {
        for index in 0..<5 {
            let spots = stride(from: 0.0, through: 600, by: 7).map { WelcomeBackdrop.spot(index, at: $0) }
            XCTAssertTrue(spots.allSatisfy { (0...1).contains($0.x) && (0...1).contains($0.y) })
            XCTAssertNotEqual(spots.first, spots.last, "they move")
        }
    }

    func testTheTitleIsSetDownInOrder() {
        let delays = (0..<10).map(WelcomeTitle.delay)
        XCTAssertEqual(delays, delays.sorted())
        XCTAssertLessThan(delays.last!, 1.0, "all in within a second")
    }
}

/// The welcome is Search's plain monochrome one unless the stage is on.
final class WelcomeStyleTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testPlainByDefaultAndOnlyTheKeyTurnsTheStageOn() {
        let defaults = Store.settings
        let before = defaults.object(forKey: WelcomeStyle.key)
        defer { before.map { defaults.set($0, forKey: WelcomeStyle.key) } ?? defaults.removeObject(forKey: WelcomeStyle.key) }
        defaults.removeObject(forKey: WelcomeStyle.key)
        XCTAssertTrue(WelcomeStyle.plain)
        defaults.set(true, forKey: WelcomeStyle.key)
        XCTAssertFalse(WelcomeStyle.plain)
    }
}
