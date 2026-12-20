import XCTest
@testable import Search

/// Ardia's glass, by Ardia's own numbers (profile_theme.rs), and the page
/// border.
final class ArdiaGlassTests: XCTestCase {
    func testTheColourLayerIsArdias() {
        // Pass-through all the way: the layer itself, 0.2 to 0.75.
        XCTAssertEqual(ArdiaGlass.colourAlpha(intensity: 0, passThrough: 1), 0.2, accuracy: 1e-9)
        XCTAssertEqual(ArdiaGlass.colourAlpha(intensity: 1, passThrough: 1), 0.75, accuracy: 1e-9)
        XCTAssertEqual(ArdiaGlass.colourAlpha(intensity: 0.6, passThrough: 1), 0.53, accuracy: 1e-9)
        // None of it: the colour whole.
        XCTAssertEqual(ArdiaGlass.colourAlpha(intensity: 0.3, passThrough: 0), 1, accuracy: 1e-9)
    }

    func testTheBaseUnderTheColourIsArdias() {
        // Dark: 0.35 × the layer, held to a half.
        XCTAssertEqual(ArdiaGlass.baseAlpha(intensity: 0.6, passThrough: 1, dark: true), 0.175, accuracy: 1e-9)
        XCTAssertEqual(ArdiaGlass.baseAlpha(intensity: 0, passThrough: 1, dark: true), 0.07, accuracy: 1e-9)
        XCTAssertEqual(ArdiaGlass.baseAlpha(intensity: 0.6, passThrough: 1, dark: false), 0.5, accuracy: 1e-9)
        XCTAssertEqual(ArdiaGlass.baseAlpha(intensity: 0.6, passThrough: 0, dark: true), 0)
        XCTAssertEqual(ArdiaGlass.material(dark: true).rawValue, 29, "Ardia's private dark material")
        XCTAssertEqual(ArdiaGlass.material(dark: false), .hudWindow)
    }

    @MainActor func testThePageBorderThinsAndTheCornerFollows() {
        let before = Store.settings.object(forKey: CardGap.key)
        defer { Store.settings.set(before, forKey: CardGap.key) }
        Store.settings.removeObject(forKey: CardGap.key)
        XCTAssertEqual(Metrics.cardGap, 8, "Search's own unless set")
        let radius = Metrics.cardRadius
        CardGap.set(3)
        XCTAssertEqual(Metrics.cardGap, 3)
        if WindowCorners.system > 0 { XCTAssertEqual(Metrics.cardRadius, radius + 5, accuracy: 1e-9) }
        CardGap.set(40)
        XCTAssertEqual(Metrics.cardGap, 8, "never wider than Search's")
    }

    @MainActor func testEachSpaceChoosesSmokyOrSettingsGlass() throws {
        let suite = "savannah.ardia-glass.\(UUID().uuidString)"
        let store = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { store.removePersistentDomain(forName: suite) }
        let before = Store.settings.object(forKey: ArdiaGlass.key)
        defer { Store.settings.set(before, forKey: ArdiaGlass.key) }
        let glass = SpaceGlass(store: store)
        let space = UUID()

        Store.settings.set(false, forKey: ArdiaGlass.key)
        XCTAssertFalse(glass.ardia(space), "unchosen: Settings' choice")
        Store.settings.set(true, forKey: ArdiaGlass.key)
        XCTAssertTrue(glass.ardia(space))

        glass.ardiaBinding(space).wrappedValue = false
        XCTAssertFalse(glass.ardia(space), "the space's own choice over Settings'")
        XCTAssertTrue(glass.ardia(UUID()), "another space keeps Settings'")
        XCTAssertFalse(SpaceGlass(store: store).ardia(space), "kept")
    }
}
