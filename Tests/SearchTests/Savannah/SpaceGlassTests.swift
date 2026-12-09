import XCTest
@testable import Search

/// Each space keeps its own Transparency and Grain (SpaceGlass); one
/// without its own wears Settings'.
@MainActor
final class SpaceGlassTests: XCTestCase {
    private var store: UserDefaults!
    private let suite = "savannah.spaceglass.tests"

    override func setUp() {
        super.setUp()
        UserDefaults().removePersistentDomain(forName: suite)
        store = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suite)
        super.tearDown()
    }

    func testOneSpacesSettingsLeaveTheOthersAlone() {
        let glass = SpaceGlass(store: store)
        let prefs = Shared.prefs
        let a = UUID(), b = UUID()
        glass.setClear(0.9, for: a)
        glass.setGrain(0.7, for: a)
        XCTAssertEqual(glass.clear(a, prefs), 0.9)
        XCTAssertEqual(glass.grain(a, prefs), 0.7)
        XCTAssertEqual(glass.clear(b, prefs), prefs.glassClear)
        XCTAssertEqual(glass.grain(b, prefs), prefs.glassGrain)
        XCTAssertEqual(glass.clear(nil, prefs), prefs.glassClear)
    }

    func testTheyAreKeptAndHeldInRange() {
        let a = UUID()
        SpaceGlass(store: store).setClear(1.4, for: a)
        let again = SpaceGlass(store: store)
        XCTAssertEqual(again.levels[a]?.clear, 1)
        XCTAssertNil(again.levels[a]?.grain)
    }

    func testAGoneSpaceTakesItsSettingsWithIt() {
        let glass = SpaceGlass(store: store)
        let a = UUID()
        glass.setGrain(0.4, for: a)
        glass.forget(a)
        XCTAssertNil(glass.levels[a])
        XCTAssertNil(SpaceGlass(store: store).levels[a])
    }
}
