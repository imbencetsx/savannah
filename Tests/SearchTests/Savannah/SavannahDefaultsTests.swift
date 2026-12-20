import XCTest
@testable import Search

final class SavannahDefaultsTests: XCTestCase {
    func testALookOfItsOwnOutsideATestWorld() {
        let ours = SavannahDefaults.registered(testing: false)
        XCTAssertEqual(ours[CleanLook.key] as? Bool, true)
        XCTAssertEqual(ours["window.glass.style"] as? String, "liquid")
        XCTAssertEqual(ours["tabs.newPlace"] as? String, "top")
        XCTAssertEqual(ours["address.shown"] as? Bool, true)
        // Every size it starts at is one Sidebar sizing would keep.
        let sizes = ours[SidebarMeasure.settingsKey] as? [String: Double] ?? [:]
        XCTAssertEqual(sizes.count, SidebarMeasure.allCases.count - 1, "every measure but the width")
        for (name, value) in sizes {
            let measure = SidebarMeasure(rawValue: name)
            XCTAssertNotNil(measure, name)
            XCTAssertTrue(measure?.range.contains(CGFloat(value)) ?? false, name)
        }
    }

    func testTheSidebarOnTheRightAndNothingOfThisMacs() {
        let ours = SavannahDefaults.registered(testing: false)
        let keys = Set(ours.keys)
        XCTAssertEqual(ours["sidebar.position"] as? String, "right")
        // Nothing that tells a new install from an old one.
        for trace in SyncDefault.traces + SidebarDefault.traces + ["sidebar", "manner"] {
            XCTAssertFalse(keys.contains(trace), trace)
        }
        for key in keys {
            XCTAssertFalse(key.hasPrefix("search.") || key.hasPrefix("passwords") || key.hasPrefix("icloud")
                || key.hasPrefix("sync") || key.hasPrefix("NSWindow") || key.hasPrefix("spoof"), key)
        }
    }

    /// Sidebar sizing starts off, and the column is drawn at the same sizes
    /// it would start at turned on.
    func testSidebarSizingOffAtTheSameSizes() {
        let ours = SavannahDefaults.registered(testing: false)
        XCTAssertEqual(ours[SidebarMeasure.onKey] as? Bool, false)
        let sizes = ours[SidebarMeasure.settingsKey] as? [String: Double] ?? [:]
        for measure in SidebarMeasure.allCases where measure != .width {
            XCTAssertEqual(sizes[measure.rawValue].map { CGFloat($0) }, CleanLook.size(measure), measure.rawValue)
        }
        XCTAssertEqual(ours["sidebar.width"] as? Double, Double(CleanLook.width))
    }

    /// The first space's glass reads back as SpaceGlass keeps it.
    func testTheFirstSpacesGlass() throws {
        let levels = try JSONDecoder().decode([String: SpaceGlass.Levels].self, from: SavannahDefaults.firstSpaceGlass)
        let first = try XCTUnwrap(levels[Space.firstID.uuidString])
        XCTAssertEqual(first.ardia, true)
        XCTAssertEqual(first.clear, 0.92)
    }

    func testATestWorldStartsFromSearchsLook() {
        XCTAssertTrue(SavannahDefaults.registered(testing: true).isEmpty)
    }
}
