import XCTest
@testable import Search

/// The traffic lights set elsewhere with Sidebar sizing (experimental):
/// where they always were while it is off, its two sliders while it is on,
/// and the column's first row giving the doors after them the same room.
@MainActor
final class SidebarLightsTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testTheLightsMoveOnlyWithSidebarSizingOn() {
        let prefs = Shared.prefs
        let previous = (prefs.tabsLayout, prefs.sidebarSizing)
        defer {
            (prefs.tabsLayout, prefs.sidebarSizing) = previous
            prefs.resetSidebarSizes()
        }
        prefs.tabsLayout = .left
        prefs.sidebarSizing = false
        prefs.setSidebarSize(40, for: .lightsLeft)
        prefs.setSidebarSize(30, for: .lightsTop)
        XCTAssertEqual(Lights.centre, CGPoint(x: Lights.homeX, y: Metrics.strip / 2), "off: where they always were")
        XCTAssertEqual(Lights.shift, 0)

        prefs.sidebarSizing = true
        XCTAssertEqual(Lights.centre, CGPoint(x: 40, y: 30))
        XCTAssertEqual(Lights.shift, 40 - Lights.homeX)
        let width: CGFloat = 320
        XCTAssertEqual(SideBar.lights(width, lightsAway: false, fold: false, prefs: prefs), Metrics.sideLights + Lights.shift,
                       "the doors after them keep their room")

        prefs.setSidebarSize(500, for: .lightsLeft)
        XCTAssertEqual(Lights.centre.x, SidebarMeasure.lightsLeft.range.upperBound, "held to its range")
    }

    /// Lower than the top bar, the lights lay over back, forward and reload
    /// gone down to their own row in a narrow column: they stay in the bar,
    /// whatever was set before the bar was made shorter.
    func testTheLightsStayInsideTheTopBar() {
        let prefs = Shared.prefs
        let previous = (prefs.tabsLayout, prefs.sidebarSizing)
        defer {
            (prefs.tabsLayout, prefs.sidebarSizing) = previous
            prefs.resetSidebarSizes()
        }
        prefs.tabsLayout = .left
        prefs.sidebarSizing = true
        prefs.setSidebarSize(40, for: .lightsTop)
        XCTAssertEqual(prefs.sidebarSize(.lightsTop), 40, "inside the usual bar")
        prefs.setSidebarSize(32, for: .topBar)
        XCTAssertEqual(prefs.sidebarSize(.lightsTop), 32 - Preferences.lightsFoot, "held inside a shorter bar")
        XCTAssertEqual(prefs.sidebarRange(.lightsTop).upperBound, 32 - Preferences.lightsFoot)
        XCTAssertLessThanOrEqual(Lights.centre.y + 7, Metrics.strip, "a light's foot within the bar")
        prefs.setSidebarSize(72, for: .topBar)
        XCTAssertEqual(prefs.sidebarSize(.lightsTop), 40, "where it was set, once there is room again")
    }
}
