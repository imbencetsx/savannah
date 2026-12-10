import XCTest
@testable import Search

/// Each space keeps its own Transparency and Grain (SpaceGlass); one
/// without its own wears Settings'.
@MainActor
final class SpaceGlassTests: XCTestCase {
    private var store: UserDefaults!
    private let suite = "savannah.spaceglass.tests"

    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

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
        let remaining = UUID()
        glass.setClear(0.7, for: remaining)
        glass.forgetRemoved(keeping: [remaining])
        XCTAssertNil(glass.levels[a])
        let persisted = SpaceGlass(store: store)
        XCTAssertNil(persisted.levels[a])
        XCTAssertEqual(persisted.levels[remaining]?.clear, 0.7)
    }

    func testPersistedSpaceRemovalClearsItsLevelsWithoutAWindow() {
        let saved = Spaces.read()
        let space = Space(id: UUID(), name: "To remove", colour: 0)
        defer { Spaces.write(saved) }
        Spaces.write(saved + [space])
        SpaceGlass.shared.setGrain(0.35, for: space.id)
        XCTAssertEqual(SpaceGlass.shared.levels[space.id]?.grain, 0.35)
        Spaces.write(saved.filter { $0.profileID == space.profileID }, profile: space.profileID)
        XCTAssertNil(SpaceGlass.shared.levels[space.id])
        XCTAssertNil(SpaceGlass().levels[space.id])
    }

    func testSwipeUsesTheDestinationLevelsBeforeTheSpaceChanges() {
        let glass = SpaceGlass(store: store)
        let a = UUID(), b = UUID()
        glass.setClear(0.2, for: a)
        glass.setClear(0.8, for: b)
        glass.setGrain(0.3, for: a)
        glass.setGrain(0.9, for: b)
        let mix = Mixing(from: nil, toward: nil, amount: 1, fromSpace: a, towardSpace: b)
        XCTAssertEqual(mix.glassLevel { glass.clear($0, Shared.prefs) }, 0.8)
        XCTAssertEqual(mix.glassLevel { glass.grain($0, Shared.prefs) }, 0.9)
    }
}
