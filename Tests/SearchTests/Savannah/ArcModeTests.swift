import AppKit
import SwiftUI
import XCTest
@testable import Search

/// Arc mode (ArcMode.swift): off unless turned on; on, the tabs in a column
/// and the page on a card, put back as they were when it goes off; the
/// window washed where a space has no colour, the column's raised greys,
/// roomier sizes and a softer card, and none of it with Arc mode off.
@MainActor
final class ArcModeTests: XCTestCase {
    private let keys = ["sidebar", "sidebar.icons", "sidebar.position", "layout.cards", "sidebar.roomy", "sidebar.roomy.squares",
                        ArcMode.key, ArcMode.beforeKey, SidebarMeasure.onKey, SidebarMeasure.settingsKey]
    private var saved: [(String, Any?)] = []

    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    override func setUp() {
        super.setUp()
        saved = keys.map { ($0, Store.settings.object(forKey: $0)) }
        keys.forEach(Store.settings.removeObject(forKey:))
    }

    override func tearDown() {
        for (key, value) in saved {
            if let value { Store.settings.set(value, forKey: key) } else { Store.settings.removeObject(forKey: key) }
        }
        super.tearDown()
    }

    func testOffByDefaultAndThenSearchsOwn() {
        let prefs = Preferences()
        XCTAssertFalse(prefs.arcMode)
        XCTAssertNil(ArcMode.wash(prefs))
        XCTAssertNil(ArcMode.greys(prefs, onFrame: true))
        XCTAssertEqual(ArcMode.cardRadius(prefs, search: Metrics.cardRadius), Metrics.cardRadius)
        XCTAssertFalse(ArcMode.softCard(prefs))
        XCTAssertEqual(prefs.defaultSidebarSize(.tabHeight), 28, "Search's row")
    }

    func testTurningOnLaysTheTabsOutAsArcAndOffPutsThemBack() {
        let prefs = Preferences()
        prefs.tabsLayout = .top
        prefs.cards = false
        prefs.setArcMode(true)
        XCTAssertTrue(prefs.arcMode)
        XCTAssertEqual(prefs.tabsLayout, .left)
        XCTAssertTrue(prefs.cards)
        XCTAssertTrue(Preferences().arcMode, "kept")

        prefs.setArcMode(false)
        XCTAssertFalse(prefs.arcMode)
        XCTAssertEqual(prefs.tabsLayout, .top, "the tabs back across the top")
        XCTAssertFalse(prefs.cards, "the page off its card again")
        XCTAssertNil(Store.settings.object(forKey: ArcMode.beforeKey))
    }

    func testWhatWasAlreadyArcsStaysWhenTurnedOff() {
        let prefs = Preferences()
        prefs.tabsLayout = .left
        prefs.cards = true
        prefs.setArcMode(true)
        prefs.setArcMode(false)
        XCTAssertEqual(prefs.tabsLayout, .left)
        XCTAssertTrue(prefs.cards)
    }

    func testALayoutChosenWhileOnIsKept() {
        let prefs = Preferences()
        prefs.tabsLayout = .top
        prefs.setArcMode(true)
        prefs.tabsLayout = .right
        prefs.setArcMode(false)
        XCTAssertEqual(prefs.tabsLayout, .right, "a change made since isn't undone")
    }

    func testRoomierRowsAndTallerTilesUnlessSidebarSizingSaysOtherwise() {
        let prefs = Preferences()
        prefs.setArcMode(true)
        XCTAssertEqual(prefs.sideRow, 34)
        XCTAssertEqual(prefs.pinSquare, 44)
        XCTAssertEqual(prefs.sideRowGap, 3)
        prefs.roomyTabs = true
        XCTAssertEqual(prefs.sideRow, 38)
        XCTAssertEqual(prefs.pinSquare, 50)
        prefs.roomyTabs = false

        prefs.sidebarSizing = true
        prefs.setSidebarSize(30, for: .tabHeight)
        XCTAssertEqual(prefs.sideRow, 30, "a size chosen in Sidebar sizing wins")
        XCTAssertEqual(prefs.pinSquare, 44, "the rest still Arc mode's")
        prefs.resetSidebarSizes()
        prefs.sidebarSizing = false

        prefs.setArcMode(false)
        XCTAssertEqual(prefs.sideRow, 28)
    }

    func testRaisedGreysOnlyBesideTheCard() throws {
        let prefs = Preferences()
        prefs.setArcMode(true)
        XCTAssertNil(ArcMode.greys(prefs, onFrame: false), "on a white ground, Search's own")
        let greys = try XCTUnwrap(ArcMode.greys(prefs, onFrame: true))
        // Lighter than the window under it: white, where Search's are black.
        for (name, strength) in [(NSAppearance.Name.aqua, 0.84), (.darkAqua, 0.135)] {
            var white: CGFloat = 0, alpha: CGFloat = 0
            try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                NSColor(greys.wash).usingColorSpace(.deviceGray)?.getWhite(&white, alpha: &alpha)
            }
            XCTAssertEqual(white, 1, accuracy: 0.01, "\(name.rawValue): the live row is white, raised off the window")
            XCTAssertEqual(alpha, strength, accuracy: 0.01, name.rawValue)
        }
    }

    func testTheWindowIsWashedWhereTheSpaceHasNoColour() {
        let prefs = Preferences()
        prefs.setArcMode(true)
        XCTAssertEqual(ArcMode.wash(prefs), .gradient(ArcMode.gradient))
        XCTAssertEqual(ArcMode.gradient.colours.count, 2)
        prefs.setArcMode(false)
        XCTAssertNil(ArcMode.wash(prefs))
    }

    func testTheCardIsRounderAndSoftButEdgeToEdgeStaysSquare() {
        let prefs = Preferences()
        prefs.setArcMode(true)
        XCTAssertEqual(ArcMode.cardRadius(prefs, search: Metrics.cardRadius), max(ArcMode.cardRadius, Metrics.cardRadius))
        XCTAssertEqual(ArcMode.cardRadius(prefs, search: 6), ArcMode.cardRadius, "rounder than a small card")
        XCTAssertEqual(ArcMode.cardRadius(prefs, search: 0), 0, "edge to edge, no corners")
        XCTAssertTrue(ArcMode.softCard(prefs))
    }

    func testSettingsHasItsSwitchAfterTheTabsLayout() throws {
        let ids = SettingsIndex.items.map(\.id)
        let layout = try XCTUnwrap(ids.firstIndex(of: "tabs.layout"))
        XCTAssertEqual(ids.firstIndex(of: ArcMode.key), layout + 1)
        XCTAssertTrue(SavannahSettings.isOurs(try XCTUnwrap(SettingsIndex.item(ArcMode.key))))
        XCTAssertFalse(SettingsIndex.find("arc mode").isEmpty)
        XCTAssertFalse(SettingsIndex.find("zen").isEmpty)
        XCTAssertTrue(SavannahSettingsControl.draws(ArcMode.key))

        let prefs = Preferences()
        XCTAssertTrue(SettingsIndex.apply(ArcMode.key, true, to: prefs))
        XCTAssertTrue(prefs.arcMode)
        XCTAssertEqual(SettingsIndex.values(prefs)["look.arc.on"] as? Bool, true)
        XCTAssertFalse(SettingsIndex.apply(ArcMode.key, "yes", to: prefs), "only a switch's value")
        XCTAssertTrue(SettingsIndex.apply(ArcMode.key, false, to: prefs))
        XCTAssertFalse(prefs.arcMode)
    }

    // MARK: - after the second review

    /// The side and the icons under a layout come back too, after a
    /// relaunch: the right-hand column of icons, not the left one.
    func testTheSideAndIconsComeBackAfterARelaunch() {
        let prefs = Preferences()
        prefs.tabsLayout = .right
        prefs.tabsLayout = .icons
        XCTAssertEqual(prefs.sidePosition, .right)
        prefs.setArcMode(true)
        XCTAssertEqual(prefs.tabsLayout, .left)

        let relaunched = Preferences()
        XCTAssertTrue(relaunched.arcMode)
        relaunched.setArcMode(false)
        XCTAssertEqual(relaunched.tabsLayout, .icons)
        XCTAssertEqual(relaunched.sidePosition, .right, "the icons on the right, where they were")
        XCTAssertTrue(Preferences().sideIcons)
        XCTAssertEqual(Preferences().sidePosition, .right)
    }

    /// The tabs across the top keep the side and icons chosen under them.
    func testTheTopLayoutKeepsTheSideUnderIt() {
        let prefs = Preferences()
        prefs.tabsLayout = .right
        prefs.tabsLayout = .top
        prefs.setArcMode(true)
        prefs.setArcMode(false)
        XCTAssertEqual(prefs.tabsLayout, .top)
        prefs.tabsLayout = .icons
        XCTAssertEqual(prefs.sidePosition, .right, "the column comes back on the right")
    }

    /// What an earlier build kept (the layout alone) still goes back.
    func testAnEarlierBuildsLayoutStillGoesBack() {
        let prefs = Preferences()
        prefs.setArcMode(true)
        Store.settings.set(["layout": TabsLayout.top.rawValue], forKey: ArcMode.beforeKey)
        prefs.setArcMode(false)
        XCTAssertEqual(prefs.tabsLayout, .top)
    }

    /// Bigger pinned squares off: Arc mode's shorter tiles even with roomy
    /// rows, as Search's are.
    func testThePinnedSquaresFollowBiggerPinnedSquares() {
        let prefs = Preferences()
        prefs.setArcMode(true)
        prefs.roomyTabs = true
        prefs.roomySquares = false
        XCTAssertEqual(prefs.sideRow, 38, "the rows still roomy")
        XCTAssertEqual(prefs.pinSquare, 44, "the squares the smaller ones")
        prefs.roomySquares = true
        XCTAssertEqual(prefs.pinSquare, 50)
        XCTAssertEqual(ArcMode.size(.pinHeight, roomy: true, squares: false), 44)
        XCTAssertEqual(ArcMode.size(.pinHeight, roomy: false, squares: true), 44)
    }

    /// The window's own wash and its strength, as a real window has them:
    /// Rich in a regular window, nothing in a private one.
    func testARegularWindowIsWashedAndAPrivateOneIsNot() {
        _ = NSApplication.shared
        let prefs = Shared.prefs
        let spaces = prefs.usesSpaces, arc = prefs.arcMode
        let regular = Browser(record: WindowRecord())
        let secret = Browser(record: WindowRecord(), privateWindow: true)
        defer {
            prefs.setArcMode(arc)
            prefs.usesSpaces = spaces
            for browser in [regular, secret] { browser.closeAll() }
        }
        prefs.usesSpaces = false
        prefs.setArcMode(false)
        XCTAssertNil(regular.wash, "Search's: no wash")
        XCTAssertEqual(regular.washStrength, .subtle)

        prefs.setArcMode(true)
        XCTAssertEqual(regular.wash, .gradient(ArcMode.gradient))
        XCTAssertEqual(regular.washStrength, .rich, "in colour, as Arc's window is")
        XCTAssertFalse(secret.regularWindow)
        XCTAssertNil(secret.wash, "a private window keeps its own look")
        XCTAssertEqual(secret.washStrength, .subtle)
    }

    /// The focused pane's row on a tile is lighter than the tile, and the
    /// titles not in front dark enough to read on the coloured ground.
    func testTheRowOnATileIsLighterAndTheTitlesReadable() throws {
        let greys = ArcMode.arcGreys
        let light = try XCTUnwrap(NSAppearance(named: .aqua))
        func grey(_ colour: Color) -> (white: CGFloat, alpha: CGFloat) {
            var white: CGFloat = 0, alpha: CGFloat = 0
            light.performAsCurrentDrawingAppearance {
                NSColor(colour).usingColorSpace(.deviceGray)?.getWhite(&white, alpha: &alpha)
            }
            return (white, alpha)
        }
        let tile = grey(greys.tile), onTile = grey(greys.washOnTile), hover = grey(greys.hoverOnTile)
        XCTAssertEqual(onTile.white, 1, accuracy: 0.01, "white, never darker than the tile")
        XCTAssertGreaterThan(onTile.alpha, tile.alpha)
        XCTAssertEqual(hover.white, 1, accuracy: 0.01)
        XCTAssertLessThan(hover.alpha, onTile.alpha)

        // Black ink over the Rich wash at its lightest, the gradient's
        // first colour toned into the light window's ground.
        let muted = grey(greys.muted)
        XCTAssertEqual(muted.white, 0, accuracy: 0.01)
        let ground: CGFloat = 0.9 // sRGB, lighter than the wash ever is
        let text = ground * (1 - muted.alpha)
        func luminance(_ value: CGFloat) -> CGFloat {
            value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
        }
        let contrast = (luminance(ground) + 0.05) / (luminance(text) + 0.05)
        XCTAssertGreaterThanOrEqual(contrast, 4.5, "inactive titles at 4.5:1")
    }

    /// The stage's cards (two pages side by side) lifted as the window's
    /// card is, only in Arc mode and only where there is a card.
    func testTheStagesCardsAreLiftedInArcMode() {
        let prefs = Shared.prefs
        let arc = prefs.arcMode
        defer { prefs.setArcMode(arc) }
        let ground = CALayer()
        prefs.setArcMode(true)
        ArcMode.lift(ground, on: true)
        XCTAssertEqual(ground.shadowOpacity, Swift.Float(CardEdge.shadow), accuracy: 0.001)
        XCTAssertGreaterThan(ground.shadowRadius, 0)
        ArcMode.lift(ground, on: false)
        XCTAssertEqual(ground.shadowOpacity, 0, "no card, no shadow")
        prefs.setArcMode(false)
        ArcMode.lift(ground, on: true)
        XCTAssertEqual(ground.shadowOpacity, 0, "Search's crisp card")
    }

    func testTheSwitchSaysItIsTheLookOnly() throws {
        let row = try XCTUnwrap(SettingsIndex.item(ArcMode.key))
        let more = try XCTUnwrap(row.more)
        XCTAssertFalse(more.contains("Set Up Like Arc"), "the preset ranks first for its own name")
        XCTAssertTrue(more.contains("look only"))
        XCTAssertTrue(more.contains("pinned squares"))
        XCTAssertEqual(SettingsIndex.find("set up like arc").first?.id, "arc.setup")
    }

    // MARK: - after the third review

    /// New tab and the address's placeholder (faint) read at 4.5:1 on Arc
    /// mode's own wash, light and dark, and the titles not in front on a
    /// Vivid colour too.
    func testTheFaintInkReadsOnTheWash() throws {
        func contrast(_ colour: Color, over ground: CGFloat, _ name: NSAppearance.Name) throws -> CGFloat {
            var white: CGFloat = 0, alpha: CGFloat = 0
            try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                NSColor(colour).usingColorSpace(.deviceGray)?.getWhite(&white, alpha: &alpha)
            }
            func luminance(_ value: CGFloat) -> CGFloat {
                value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            let text = ground * (1 - alpha) + white * alpha
            let (a, b) = (luminance(ground) + 0.05, luminance(text) + 0.05)
            return max(a, b) / min(a, b)
        }
        let greys = ArcMode.arcGreys
        // sRGB greys a little lighter than the wash ever is, light and dark.
        XCTAssertGreaterThanOrEqual(try contrast(greys.faint, over: 0.9, .aqua), 4.5, "New tab, light")
        XCTAssertGreaterThanOrEqual(try contrast(greys.faint, over: 0.2, .darkAqua), 4.5, "New tab, dark")
        XCTAssertGreaterThanOrEqual(try contrast(greys.muted, over: 0.95, .aqua), 4.5, "titles on a light Vivid wash")
        XCTAssertGreaterThanOrEqual(try contrast(greys.muted, over: 0.2, .darkAqua), 4.5, "titles, dark")
    }

    /// The live row's edge and the address's dim parts follow Arc mode's
    /// greys only: Search's greys keep Search's.
    func testOnlyArcModesGreysAreRaised() {
        XCTAssertTrue(ArcMode.raised(ArcMode.arcGreys))
        XCTAssertFalse(ArcMode.raised(.frame))
        XCTAssertFalse(ArcMode.raised(.white))
        XCTAssertEqual(ArcMode.dim(.frame), Palette.muted)
        XCTAssertEqual(ArcMode.dim(ArcMode.arcGreys), ArcMode.arcGreys.muted)
    }

    /// Every row of pinned squares as many places wide as the fullest,
    /// so five pins are three and two of one size, not three and two wide.
    func testThePinnedSquaresKeepOneSizeFromRowToRow() {
        let prefs = Preferences()
        XCTAssertNil(ArcMode.pinSlots(prefs, rows: [3, 2], fits: 4), "Search's, with Arc mode off")
        prefs.setArcMode(true)
        XCTAssertEqual(ArcMode.pinSlots(prefs, rows: [3, 2], fits: 4), [3, 3])
        XCTAssertEqual(ArcMode.pinSlots(prefs, rows: [4, 4, 1], fits: 4), [4, 4, 4])
        XCTAssertEqual(ArcMode.pinSlots(prefs, rows: [2], fits: 4), [2], "a row alone keeps no empty places")
        XCTAssertEqual(ArcMode.pinSlots(prefs, rows: [], fits: 4), nil)
    }

    // MARK: - after the fourth review

    /// The tab you're on says its title in place of the address with the
    /// address bar in sight, whatever the look; Search's setting otherwise.
    func testTheTitleStandsInForTheAddressWithTheBarInSight() {
        let prefs = Preferences()
        let saved = (prefs.showsAddress, prefs.addressLine)
        defer { prefs.showsAddress = saved.0; prefs.addressLine = saved.1 }
        prefs.showsAddress = true
        prefs.addressLine = true
        XCTAssertFalse(ArcMode.saysAddress(prefs), "Arc mode off, the address in the bar: the title")
        prefs.setArcMode(true)
        XCTAssertFalse(ArcMode.saysAddress(prefs), "the address is in the bar: the title")
        prefs.addressLine = false
        XCTAssertTrue(ArcMode.saysAddress(prefs), "no bar: the row says it")
        prefs.showsAddress = false
        XCTAssertFalse(ArcMode.saysAddress(prefs), "turned off is off")
    }

    // MARK: - after the ninth review

    /// A private window keeps Search's greys in Arc mode: no raised rows,
    /// no live row's edge, as it keeps its own colour.
    func testAPrivateWindowKeepsSearchsGreys() {
        _ = NSApplication.shared
        let prefs = Shared.prefs
        let arc = prefs.arcMode
        let regular = Browser(record: WindowRecord())
        let secret = Browser(record: WindowRecord(), privateWindow: true)
        defer {
            prefs.setArcMode(arc)
            for browser in [regular, secret] { browser.closeAll() }
        }
        prefs.setArcMode(true)
        if !(regular.homeBehindChrome && !regular.folded) {
            XCTAssertNotNil(ArcMode.greys(for: regular, onFrame: true))
        }
        XCTAssertNil(ArcMode.greys(for: secret, onFrame: true), "Search's, in a private window")
    }

    /// In a wide column the squares stay squares: no wider than `widest`
    /// times their height, the spare room at the rows' end.
    func testWidePinnedSquaresStaySquares() throws {
        let prefs = Preferences()
        prefs.setArcMode(true)
        let (gap, square): (CGFloat, CGFloat) = (6, 44)
        func width(_ room: CGFloat) -> CGFloat {
            let fits = Int((room + gap) / (square + gap))
            let slots = ArcMode.pinSlots(prefs, rows: [3], fits: fits) ?? [3]
            return ArcMode.pinWidth(prefs, (room - CGFloat(slots[0] - 1) * gap) / CGFloat(slots[0]), square: square)
        }
        XCTAssertLessThanOrEqual(width(400), square * ArcMode.widest)
        // Rounds 10 and 11: a point wider never shrinks them while no
        // square moves up a row, for one to three pins, Bigger on and off.
        for count in 1...3 {
            for square in [CGFloat(44), 50] {
                func one(_ room: CGFloat) -> CGFloat {
                    let fits = Int((room + gap) / (square + gap))
                    let slots = ArcMode.pinSlots(prefs, rows: [count], fits: fits) ?? [count]
                    return ArcMode.pinWidth(prefs, (room - CGFloat(slots[0] - 1) * gap) / CGFloat(slots[0]), square: square)
                }
                for room in stride(from: CGFloat(120), through: 440, by: 1) {
                    XCTAssertGreaterThanOrEqual(one(room + 1), one(room), "\(count) at \(room), \(square)")
                }
            }
        }
        prefs.setArcMode(false)
        XCTAssertEqual(ArcMode.pinWidth(prefs, 160, square: square), 160, "Search's, with Arc mode off")
    }

    /// The address's buttons in Arc mode read at 3:1 on a light Vivid wash
    /// and in the dark, as non-text marks must.
    func testTheAddresssButtonsReadOnTheWash() throws {
        func contrast(_ colour: Color, over ground: CGFloat, _ name: NSAppearance.Name) throws -> CGFloat {
            var white: CGFloat = 0, alpha: CGFloat = 0
            try XCTUnwrap(NSAppearance(named: name)).performAsCurrentDrawingAppearance {
                NSColor(colour).usingColorSpace(.deviceGray)?.getWhite(&white, alpha: &alpha)
            }
            func luminance(_ value: CGFloat) -> CGFloat {
                value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            let mark = ground * (1 - alpha) + white * alpha
            let (a, b) = (luminance(ground) + 0.05, luminance(mark) + 0.05)
            return max(a, b) / min(a, b)
        }
        let ink = ArcMode.arcGreys.controlInk
        XCTAssertGreaterThanOrEqual(try contrast(ink, over: 0.7, .aqua), 3, "a Vivid wash, light")
        XCTAssertGreaterThanOrEqual(try contrast(ink, over: 0.2, .darkAqua), 3, "dark")
    }

    /// The width in Settings starts where the column with its titles can be
    /// drawn, whether or not it narrows to icons when dragged past it.
    func testTheWidthStartsWhereTheColumnCanBeDrawn() {
        let prefs = Preferences()
        let saved = prefs.narrowsToIcons
        defer { prefs.narrowsToIcons = saved }
        for narrows in [false, true] {
            prefs.narrowsToIcons = narrows
            XCTAssertEqual(prefs.sidebarRange(.width).lowerBound, Metrics.sideMin)
        }
    }
}
