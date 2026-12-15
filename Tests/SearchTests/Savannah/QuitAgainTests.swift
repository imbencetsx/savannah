import XCTest
@testable import Search

final class QuitAgainTests: XCTestCase {
    private let now = Date(timeIntervalSinceReferenceDate: 1000)

    private func decide(wanted: Bool = true, confirms: Bool = false, key: Bool = true, shown: Bool = true,
                        armed: Date? = nil) -> QuitAgain.Answer {
        QuitAgain.decide(wanted: wanted, confirms: confirms, key: key, shown: shown, armed: armed, now: now)
    }

    func testFirstKeyArms() {
        XCTAssertEqual(decide(), .arm)
    }

    func testSecondKeyWhileArmedQuits() {
        XCTAssertEqual(decide(armed: now.addingTimeInterval(-0.4)), .quit)
        XCTAssertEqual(decide(armed: now.addingTimeInterval(-QuitAgain.window + 0.05)), .quit)
    }

    func testKeyAfterTheLineIsGoneArmsAgain() {
        XCTAssertEqual(decide(armed: now.addingTimeInterval(-QuitAgain.window - 0.1)), .arm)
        // A clock set back is no second press.
        XCTAssertEqual(decide(armed: now.addingTimeInterval(5)), .arm)
    }

    func testMenuClickQuitsAtOnce() {
        XCTAssertEqual(decide(key: false), .quit)
    }

    func testOffQuitsAtOnce() {
        XCTAssertEqual(decide(wanted: false), .quit)
    }

    func testConfirmBeforeQuittingAsksInstead() {
        XCTAssertEqual(decide(confirms: true), .quit)
    }

    func testNoWindowToSaySoQuitsAtOnce() {
        XCTAssertEqual(decide(shown: false), .quit)
    }
}
