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
        XCTAssertEqual(SavannahDefaults.registered(testing: false)[FloatingAddress.key] as? Bool, true)
        store.set(true, forKey: FloatingAddress.key)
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
        XCTAssertTrue(FloatingAddress.inline(prefs, search: true, blank: true),
                      "a blank tab's address, in the bar that was clicked, not the field in the middle")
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

    /// Opened from the address bar, the field goes where the bar is, drawn
    /// by the window rather than by the page's pane; ⌘T's stays in the middle.
    func testTheFieldOpensWhereTheAddressBarIs() throws {
        _ = NSApplication.shared
        NSApp.setActivationPolicy(.prohibited)
        let prefs = Shared.prefs
        let saved = (prefs.addressLine, prefs.addressFloats, prefs.fieldOnWindow)
        let browser = Browser(record: WindowRecord())
        defer {
            browser.closeAll()
            prefs.addressLine = saved.0
            prefs.addressFloats = saved.1
            prefs.fieldOnWindow = saved.2
        }
        prefs.addressLine = true
        prefs.addressFloats = true
        prefs.fieldOnWindow = false
        let tab = browser.open(try XCTUnwrap(URL(string: "about:blank#anchored")), foreground: true)
        browser.select(tab)
        let bar = CGRect(x: 16, y: 44, width: 200, height: 30)
        FloatingAddress.place(browser, bar)
        guard browser.addressLineInSight else { throw XCTSkip("the address bar isn't in sight in this layout") }

        XCTAssertTrue(FloatingAddress.anchored(browser))
        XCTAssertEqual(FloatingAddress.anchor(for: browser), bar)
        browser.edit()
        XCTAssertFalse(browser.editingInline)
        XCTAssertTrue(browser.fieldOnWindow, "the window draws it, at the bar, not the page's pane")
        XCTAssertTrue(FloatingAddress.covers(browser), "the bar's own words step aside under it")
        browser.dismiss()
        XCTAssertFalse(FloatingAddress.covers(browser), "put away, the bar shows its words again")

        prefs.addressFloats = false
        XCTAssertNil(FloatingAddress.anchor(for: browser), "switched off: in the bar itself")
        prefs.addressFloats = true
        FloatingAddress.place(browser, .zero)
        XCTAssertNil(FloatingAddress.anchor(for: browser), "not laid out: in the middle")
    }

    /// Each bar keeps its own place, and only the one in sight is opened
    /// over: a bar from the layout before, still laid out or gone, is not.
    func testOnlyTheBarInSightIsOpenedOver() throws {
        let prefs = Shared.prefs
        let saved = (prefs.addressLine, prefs.addressFloats)
        let browser = Browser(record: WindowRecord())
        defer {
            browser.closeAll()
            prefs.addressLine = saved.0
            prefs.addressFloats = saved.1
        }
        prefs.addressLine = true
        prefs.addressFloats = true
        let tab = browser.open(try XCTUnwrap(URL(string: "about:blank#bars")), foreground: true)
        browser.select(tab)
        guard browser.addressLineInSight else { throw XCTSkip("the address bar isn't in sight in this layout") }

        let here = FloatingAddress.bar(in: browser)
        let elsewhere: FloatingAddress.Bar = here == .side ? .top : .side
        let bar = CGRect(x: 16, y: 44, width: 200, height: 30)
        FloatingAddress.place(browser, CGRect(x: 600, y: 8, width: 300, height: 28), at: elsewhere)
        XCTAssertNil(FloatingAddress.anchor(for: browser), "another layout's bar")
        FloatingAddress.place(browser, bar, at: here)
        XCTAssertEqual(FloatingAddress.anchor(for: browser), bar, "the bar in sight, whatever the other said last")
        FloatingAddress.forget(browser, at: here)
        XCTAssertNil(FloatingAddress.anchor(for: browser), "gone from the window: in the middle")
    }

    /// Over the bar, a little wider on either side, never past the window.
    func testTheAnchoredFieldStaysInTheWindow() {
        let room = CGSize(width: 1200, height: 800)
        let left = OasisOmnibox.anchoredFrame(CGRect(x: 16, y: 40, width: 200, height: 30), origin: .zero, room: room)
        XCTAssertEqual(left.minX, 12)
        XCTAssertEqual(left.width, OasisOmnibox.anchoredWidth, "wider than the bar")
        XCTAssertEqual(left.midY, 55, accuracy: 0.5, "centred on the bar")

        let right = OasisOmnibox.anchoredFrame(CGRect(x: 960, y: 40, width: 220, height: 30), origin: .zero, room: room)
        XCTAssertLessThanOrEqual(right.maxX, room.width - 8, "kept inside on the right")

        let narrow = OasisOmnibox.anchoredFrame(CGRect(x: 16, y: 40, width: 200, height: 30), origin: .zero,
                                                room: CGSize(width: 400, height: 600))
        XCTAssertEqual(narrow.width, 384)
        XCTAssertGreaterThanOrEqual(narrow.minX, 8)

        let shifted = OasisOmnibox.anchoredFrame(CGRect(x: 16, y: 40, width: 200, height: 30),
                                                 origin: CGPoint(x: 0, y: 28), room: room)
        XCTAssertEqual(shifted.midY, 27, accuracy: 0.5, "in this view's own coordinates")

        // Above the page, beside the window's buttons, in a narrow window.
        let toolbar = CGRect(x: 150, y: 12, width: 300, height: 28)
        let beside = OasisOmnibox.anchoredFrame(toolbar, origin: .zero, room: CGSize(width: 660, height: 600))
        XCTAssertGreaterThanOrEqual(beside.minX, toolbar.minX - 4, "never over the window's buttons")
        XCTAssertLessThanOrEqual(beside.maxX, 652, "narrowed to the room there is")
        XCTAssertGreaterThan(beside.width, toolbar.width)

        // The column on the right: the buttons are past the bar's end.
        let lightsRight = CGRect(x: 469, y: 18, width: 46, height: 14)
        let before = OasisOmnibox.anchoredFrame(CGRect(x: 120, y: 12, width: 300, height: 28), origin: .zero,
                                                room: CGSize(width: 900, height: 600), lights: lightsRight)
        XCTAssertLessThanOrEqual(before.maxX, lightsRight.minX - 8, "stops short of the buttons")
        XCTAssertEqual(before.midY, 26, accuracy: 0.5, "still on the bar")

        // Too little room beside them: under the band, the window's width.
        let tight = OasisOmnibox.anchoredFrame(CGRect(x: 150, y: 12, width: 120, height: 28), origin: .zero,
                                               room: CGSize(width: 380, height: 600),
                                               lights: CGRect(x: 9, y: 18, width: 46, height: 14))
        XCTAssertLessThan(380 - 8 - 63, OasisOmnibox.leastWidth)
        XCTAssertGreaterThanOrEqual(tight.minY, OasisOmnibox.titleBand, "under the buttons")
        XCTAssertGreaterThanOrEqual(tight.minX, 8)
        XCTAssertLessThanOrEqual(tight.maxX, 372)
    }

    /// ⌘T's field in the middle of a pane, with its chip and send button,
    /// fits a pane as wide as this; a narrower one has it drawn by the window.
    func testANarrowPaneLeavesTheFieldToTheWindow() {
        XCTAssertGreaterThanOrEqual(OasisOmnibox.fieldWidth(in: FloatingAddress.roomyPane), 360)
        XCTAssertLessThan(OasisOmnibox.fieldWidth(in: 250), 360, "Sol's compact split: too narrow")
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
