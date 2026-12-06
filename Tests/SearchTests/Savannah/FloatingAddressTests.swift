import AppKit
import XCTest
@testable import Search

/// The address opened as Zen opens its own (FloatingAddress.swift): ⌘L or a
/// click on the address bar brings up the floating field over the page,
/// not the address edited where it stands, unless turned off.
@MainActor
final class FloatingAddressTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testOnUnlessTurnedOff() {
        let store = Store.settings
        let saved = store.object(forKey: FloatingAddress.key)
        defer { if let saved { store.set(saved, forKey: FloatingAddress.key) } else { store.removeObject(forKey: FloatingAddress.key) } }
        store.removeObject(forKey: FloatingAddress.key)
        XCTAssertTrue(Preferences().addressFloats)
        store.set(false, forKey: FloatingAddress.key)
        XCTAssertFalse(Preferences().addressFloats, "turned off, it stays off")
    }

    func testOnlySearchsInlineEditIsTurnedIntoTheField() {
        let prefs = Preferences()
        let saved = prefs.addressFloats
        defer { prefs.addressFloats = saved }
        prefs.addressFloats = true
        XCTAssertFalse(FloatingAddress.inline(prefs, search: true), "the floating field instead")
        XCTAssertFalse(FloatingAddress.inline(prefs, search: false))
        prefs.addressFloats = false
        XCTAssertTrue(FloatingAddress.inline(prefs, search: true), "Search's, edited where it stands")
        XCTAssertFalse(FloatingAddress.inline(prefs, search: false))
    }

    /// ⌘L over a page with the address bar in sight: the floating field,
    /// the page's address in it, and Escape puts it away.
    func testCommandLOverAPageFloats() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let prefs = Shared.prefs
        let saved = (prefs.addressLine, prefs.addressFloats)
        let browser = Browser(record: WindowRecord())
        defer {
            browser.closeAll()
            prefs.addressLine = saved.0
            prefs.addressFloats = saved.1
        }
        prefs.addressLine = true
        let address = try XCTUnwrap(URL(string: "about:blank#floating-address"))
        let tab = browser.open(address, foreground: true)
        browser.select(tab)
        XCTAssertFalse(tab.isBlank)

        prefs.addressFloats = true
        browser.edit()
        XCTAssertTrue(browser.editing)
        XCTAssertFalse(browser.editingInline, "over the page, not in the address bar")
        XCTAssertFalse(browser.typed.isEmpty, "the page's address, to type over")
        browser.dismiss()
        XCTAssertFalse(browser.editing)

        prefs.addressFloats = false
        browser.edit()
        XCTAssertEqual(browser.editingInline, browser.addressLineInSight, "Search's way, switched off")
        browser.dismiss()
    }

    func testSettingsHasItsSwitchUnderTheAddressBar() throws {
        let ids = SettingsIndex.items.map(\.id)
        let place = try XCTUnwrap(ids.firstIndex(of: "address.place"))
        XCTAssertEqual(ids.firstIndex(of: FloatingAddress.id), place + 1)
        let row = try XCTUnwrap(SettingsIndex.item(FloatingAddress.id))
        XCTAssertEqual(row.parent, "address.shown")
        XCTAssertTrue(SavannahSettingsControl.draws(FloatingAddress.key))
        XCTAssertTrue(SettingsIndex.find("zen url bar").contains { $0.id == FloatingAddress.id })

        let prefs = Preferences()
        let saved = prefs.addressFloats
        defer { prefs.addressFloats = saved }
        XCTAssertTrue(SettingsIndex.apply(FloatingAddress.key, false, to: prefs))
        XCTAssertFalse(prefs.addressFloats)
        XCTAssertEqual(SettingsIndex.values(prefs)["address.floats.on"] as? Bool, false)
        XCTAssertFalse(SettingsIndex.apply(FloatingAddress.key, "on", to: prefs), "only a switch's value")
    }
}
