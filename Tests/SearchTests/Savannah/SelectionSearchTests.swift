import XCTest
@testable import Search

/// The Search button over selected words (SelectionSearch): what a page may
/// send, and where the button goes.
@MainActor
final class SelectionSearchTests: XCTestCase {
    private func selected(x: Double = 100, y: Double = 200, w: Double = 80, h: Double = 18,
                          vw: Double = 1000, vh: Double = 800, text: String = "liquid glass") -> SelectionSearch.Selected? {
        SelectionSearch.Selected(["text": text, "x": x, "y": y, "w": w, "h": h, "vw": vw, "vh": vh] as [String: Any])
    }

    func testOnlyWordsWithABoxAreOffered() {
        XCTAssertEqual(selected()?.text, "liquid glass")
        XCTAssertEqual(selected(text: "  spaced out \n")?.text, "spaced out")
        XCTAssertNil(selected(text: "   "))
        XCTAssertNil(selected(text: String(repeating: "a", count: SelectionSearch.longest + 1)))
        XCTAssertNil(selected(vw: 0))
        XCTAssertNil(selected(x: -4600), "hidden text, out of sight")
        XCTAssertNil(selected(y: 900), "below the window")
        XCTAssertNil(SelectionSearch.Selected(["hide": true]))
        XCTAssertNil(SelectionSearch.Selected("not a message"))
    }

    func testItGoesCentredAboveTheWords() throws {
        let place = SelectionSearch.place(try XCTUnwrap(selected()), in: CGSize(width: 1000, height: 800),
                                          button: CGSize(width: 100, height: 46))
        XCTAssertEqual(place.x, 140 - 50, accuracy: 0.01)
        XCTAssertEqual(place.y, 200 - 46, accuracy: 0.01)
    }

    func testUnderTheWordsWithNoRoomAbove() throws {
        let place = SelectionSearch.place(try XCTUnwrap(selected(y: 10)), in: CGSize(width: 1000, height: 800),
                                          button: CGSize(width: 100, height: 46))
        XCTAssertEqual(place.y, 28, accuracy: 0.01)
    }

    func testKeptInsideTheView() throws {
        let place = SelectionSearch.place(try XCTUnwrap(selected(x: 980, w: 15)), in: CGSize(width: 1000, height: 800),
                                          button: CGSize(width: 100, height: 46))
        XCTAssertEqual(place.x, 900, accuracy: 0.01)
    }

    func testThePagesZoomIsTakenIn() throws {
        // The page at 200%: its window half as many pixels wide as the view.
        let place = SelectionSearch.place(try XCTUnwrap(selected(x: 100, y: 200, w: 80, vw: 500, vh: 400)),
                                          in: CGSize(width: 1000, height: 800), button: CGSize(width: 100, height: 46))
        XCTAssertEqual(place.x, 280 - 50, accuracy: 0.01)
        XCTAssertEqual(place.y, 400 - 46, accuracy: 0.01)
    }

    func testOnUnlessTurnedOff() {
        let before = Store.settings.object(forKey: SelectionSearch.key)
        defer { before.map { Store.settings.set($0, forKey: SelectionSearch.key) } ?? Store.settings.removeObject(forKey: SelectionSearch.key) }
        Store.settings.removeObject(forKey: SelectionSearch.key)
        XCTAssertTrue(SelectionSearch.wanted)
        SelectionSearch.wanted = false
        XCTAssertFalse(SelectionSearch.wanted)
    }

    /// The dark glass lets the page through, but white still reads on it.
    func testDarkGlassIsSmokeNotInk() {
        XCTAssertLessThan(DarkGlass.shade, 0.6)
        XCTAssertGreaterThan(DarkGlass.shade, 0.3)
    }
}
