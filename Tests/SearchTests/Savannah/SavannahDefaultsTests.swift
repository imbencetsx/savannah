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

    func testTheSidebarOnTheLeftAndNothingOfThisMacs() {
        let keys = Set(SavannahDefaults.registered(testing: false).keys)
        XCTAssertFalse(keys.contains("sidebar.position"), "Search's left")
        // Nothing that tells a new install from an old one.
        for trace in SyncDefault.traces + SidebarDefault.traces + ["sidebar", "manner"] {
            XCTAssertFalse(keys.contains(trace), trace)
        }
        for key in keys {
            XCTAssertFalse(key.hasPrefix("search.") || key.hasPrefix("passwords") || key.hasPrefix("icloud")
                || key.hasPrefix("sync") || key.hasPrefix("NSWindow") || key.hasPrefix("spoof"), key)
        }
    }

    func testATestWorldStartsFromSearchsLook() {
        let test = SavannahDefaults.registered(testing: true)
        XCTAssertEqual(Set(test.keys), ["address.shown", "newtab.floating"])
    }
}
