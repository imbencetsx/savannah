import SwiftUI
import XCTest
@testable import Search

/// Each space keeps its own Transparency, Grain and Glass tuning (SpaceGlass); one
/// without its own wears Settings'.
@MainActor
final class SpaceGlassTests: XCTestCase {
    private var store: UserDefaults!
    private let suite = "savannah.spaceglass.tests-\(getpid())" // one per process: the parallel run has each test in its own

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

    func testControlOpacityIsSavedPerSpaceAndCanHideAllGlass() {
        let glass = SpaceGlass(store: store)
        let a = UUID(), b = UUID()
        XCTAssertEqual(glass.controlOpacity(a), 0.65)
        glass.controlOpacityBinding(a).wrappedValue = 0
        XCTAssertEqual(SpaceGlass(store: store).controlOpacity(a), 0)
        glass.controlOpacityBinding(a).wrappedValue = 0.35
        XCTAssertEqual(SpaceGlass(store: store).controlOpacity(a), 0.35)
        glass.controlOpacityBinding(a).wrappedValue = 1.4
        let again = SpaceGlass(store: store)
        XCTAssertEqual(again.controlOpacity(a), 1)
        XCTAssertEqual(again.controlOpacity(b), 0.65)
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

    func testASpaceKeepsItsOwnGlassTuningAndGivesItBack() {
        let glass = SpaceGlass(store: store)
        let prefs = Shared.prefs
        let a = UUID(), b = UUID()
        XCTAssertEqual(glass.tune(a, prefs), prefs.activeGlassTune, "Settings' until it has its own")
        // The blur slider at three quarters: 2.25 times the Mac's blur.
        glass.tuneBinding(.blur, a, prefs).wrappedValue = 0.75
        glass.tintBinding(a, prefs).wrappedValue = Color(nsColor: GlassTune.colour(hex: "#FF0000")!)
        let again = SpaceGlass(store: store)
        XCTAssertTrue(again.hasOwnTune(a))
        XCTAssertEqual(again.tune(a, prefs).blur, 2.25, accuracy: 1e-9)
        XCTAssertEqual(again.tune(a, prefs).tint, "#FF0000")
        XCTAssertEqual(again.tune(a, prefs).tintAmount, 0.5, "a colour picked shows")
        XCTAssertEqual(again.tune(b, prefs), prefs.activeGlassTune, "the others keep Settings'")
        // Brightness runs from -1: the slider's middle is none.
        again.tuneBinding(.brightness, a, prefs).wrappedValue = 0.5
        XCTAssertEqual(again.tune(a, prefs).brightness, 0, accuracy: 1e-9)
        again.setTune(nil, for: a)
        XCTAssertFalse(again.hasOwnTune(a))
        XCTAssertNil(again.levels[a], "nothing of its own left")
        XCTAssertEqual(SpaceGlass(store: store).tune(a, prefs), prefs.activeGlassTune)
    }

    func testLevelsSavedBeforeTuningStillRead() throws {
        let a = UUID()
        store.set(try JSONEncoder().encode([a.uuidString: ["clear": 0.3]]), forKey: SpaceGlass.key)
        let glass = SpaceGlass(store: store)
        XCTAssertEqual(glass.clear(a, Shared.prefs), 0.3)
        XCTAssertFalse(glass.hasOwnTune(a))
    }
}
