import SwiftUI
import XCTest
@testable import Search

/// Squircles, not pills (Squircle.swift).
final class SquircleTests: XCTestCase {
    func testSmallShapesStayRound() {
        XCTAssertEqual(Squircle.radius(for: CGSize(width: 40, height: 6)), 3)
        XCTAssertEqual(Squircle.radius(for: CGSize(width: 18, height: 18)), 9)
    }

    func testBiggerShapesKeepTheirCornersToAShare() {
        let button = Squircle.radius(for: CGSize(width: 120, height: 38))
        XCTAssertLessThan(button, 19, "not a pill")
        XCTAssertEqual(button, 9 + 20 * Squircle.share, accuracy: 0.001)
        XCTAssertLessThan(Squircle.radius(for: CGSize(width: 600, height: 76)), 38)
    }

    func testTheCornersGrowWithTheShape() {
        var last: CGFloat = 0
        for height in stride(from: 4, through: 120, by: 2) {
            let radius = Squircle.radius(for: CGSize(width: 500, height: CGFloat(height)))
            XCTAssertGreaterThanOrEqual(radius, last)
            XCTAssertLessThanOrEqual(radius, CGFloat(height) / 2)
            last = radius
        }
    }

    func testCapsuleIsTheSquircleAndInsetsAsOne() {
        let rect = CGRect(x: 0, y: 0, width: 200, height: 40)
        let ours = Search.Capsule().path(in: rect)
        let squircle = RoundedRectangle(cornerRadius: Squircle.radius(for: rect.size), style: .continuous).path(in: rect)
        XCTAssertEqual(ours.description, squircle.description)
        let inset = Search.Capsule().inset(by: 2).path(in: rect)
        XCTAssertEqual(inset.boundingRect, rect.insetBy(dx: 2, dy: 2))
    }
}
