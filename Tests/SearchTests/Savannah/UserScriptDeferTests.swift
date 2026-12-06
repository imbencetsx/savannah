import JavaScriptCore
import XCTest
@testable import Search

/// A user script run at DOMContentLoaded runs only on the address it was
/// checked on at document start: a page that moves (history.replaceState)
/// to an excluded path before then doesn't get it.
@MainActor
final class UserScriptDeferTests: XCTestCase {
    private func ran(movingTo path: String?) -> Int {
        let source = "// ==UserScript==\n// @match https://example.com/*\n// @exclude-match https://example.com/private/*\n// ==/UserScript==\nglobalThis.__ran = (globalThis.__ran || 0) + 1;"
        let header = UserScript.parseHeader(from: source)
        let wrapped = UserScript.wrap(source, matches: header.matches, excludes: header.excludes, deferred: true)
        let ctx = JSContext()!
        ctx.evaluateScript("""
        var location = { protocol: 'https:', hostname: 'example.com', host: 'example.com', pathname: '/docs', search: '' };
        var __ran = 0, __later = [];
        function EventTarget() {}
        EventTarget.prototype.addEventListener = function (type, fn) { if (type === 'DOMContentLoaded') __later.push(fn); };
        var document = Object.create(EventTarget.prototype);
        document.readyState = 'loading';
        """)
        ctx.evaluateScript(wrapped)
        if let path { ctx.evaluateScript("location.pathname = \(SiteStyles.literal(path));") }
        ctx.evaluateScript("for (var i = 0; i < __later.length; i++) __later[i]();")
        return Int(ctx.evaluateScript("__ran")?.toInt32() ?? -1)
    }

    func testRunsWhereItWasChecked() {
        XCTAssertEqual(ran(movingTo: nil), 1)
    }

    func testMovedBeforeLoadedDoesntRun() {
        XCTAssertEqual(ran(movingTo: "/private/notes"), 0, "moved to an excluded path before DOMContentLoaded")
    }
}
