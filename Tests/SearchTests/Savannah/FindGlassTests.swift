import AppKit
import WebKit
import XCTest
@testable import Search

/// ⌘F (FindGlass): where every match lies comes back with the count, and
/// each step brings the match to the middle of the screen and flashes it.
@MainActor
final class FindGlassTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testMatchesAreMarkedCentredAndFlashed() async throws {
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        let window = NSWindow(contentRect: CGRect(x: -20_000, y: -20_000, width: 800, height: 600),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = web
        window.orderFrontRegardless()
        defer { window.close() }

        web.loadHTMLString("""
            <body style="margin:0;font:16px sans-serif">
            <p>orchid near the top</p>
            <div style="height:3000px"></div>
            <p>an orchid in the middle</p>
            <div style="height:3000px"></div>
            <p>the last orchid</p>
            <script>window.ready = true;</script>
            </body>
            """, baseURL: URL(string: "https://find-glass.invalid/"))
        try await waitUntil("the page loads") {
            (try? await web.evaluateJavaScript("window.ready")) as? Bool == true
        }

        let find = PageFind()
        let first = await find.update(on: web, query: "orchid", matchCase: false, wholeWords: false, centers: false, steps: 0, generation: 1)
        XCTAssertEqual(first.count, 3)
        XCTAssertEqual(first.marks.count, 3)
        XCTAssertEqual(first.marks.first ?? 1, 0, accuracy: 0.02, "the first lies at the top")
        XCTAssertEqual(first.marks.last ?? 0, 1, accuracy: 0.02, "the last at the bottom")
        XCTAssertEqual(first.at ?? -1, first.marks.first ?? 1, accuracy: 0.001)

        let second = await find.update(on: web, query: "orchid", matchCase: false, wholeWords: false, centers: false, steps: 1, generation: 1)
        XCTAssertEqual(second.index, 2)
        XCTAssertEqual(second.at ?? 0, 0.5, accuracy: 0.05, "the current one, half way down")
        let middle = try await web.evaluateJavaScript("""
            (() => { const r = getSelection().getRangeAt(0).getBoundingClientRect();
                     return (r.top + r.height / 2) / innerHeight; })()
            """) as? Double
        XCTAssertEqual(middle ?? 0, 0.5, accuracy: 0.05, "brought to the middle of the screen")
        let flashed = try await web.evaluateJavaScript("document.getElementsByTagName('search-find-flash').length") as? Int
        XCTAssertEqual(flashed, 1, "and flashed where it lands")
        let playing = try await web.evaluateJavaScript(
            "globalThis.__searchPageFindState_v2.savannahFlash.animation?.playState ?? 'none'",
            in: nil, contentWorld: Web.world) as? String
        XCTAssertEqual(playing, "running", "the flash is playing")
    }

    func testAShortPageHasNoMarks() async throws {
        let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600))
        web.loadHTMLString("<body><p>orchid orchid</p><script>window.ready = true;</script></body>",
                           baseURL: URL(string: "https://find-glass.invalid/"))
        try await waitUntil("the page loads") {
            (try? await web.evaluateJavaScript("window.ready")) as? Bool == true
        }
        let result = await PageFind().update(on: web, query: "orchid", matchCase: false, wholeWords: false, centers: false, steps: 0, generation: 1)
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result.marks, [], "nothing to scroll to, nothing to mark")
    }

    private func waitUntil(_ message: String, _ predicate: () async throws -> Bool) async throws {
        for _ in 0..<200 {
            if try await predicate() { return }
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTFail("Timed out waiting for \(message)")
        throw NSError(domain: "FindGlassTests", code: 1)
    }
}
