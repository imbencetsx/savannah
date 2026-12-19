import AppKit
import SwiftUI
import XCTest
@testable import Search

@MainActor
final class HoverClickTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testClickOnGlassPinsTheHoveredTab() async throws {
        try await runAction(column: 0) { tab, _, browser, _ in
            XCTAssertNotNil(tab.pin)
            if tab.pin != nil { browser.unpin(tab) }
        }
    }

    func testClickOnGlassBookmarksTheHoveredTab() async throws {
        try await runAction(column: 1) { _, other, browser, url in
            XCTAssertNotNil(browser.bookmarks.bookmark(for: url))
            XCTAssertTrue(browser.active === other)
        }
    }

    func testClickOnGlassSplitsTheHoveredTab() async throws {
        try await runAction(column: 2) { tab, other, browser, _ in
            XCTAssertTrue(browser.split(for: tab)?.contains(other.id) == true)
            browser.leaveSplit(tab)
        }
    }

    private func runAction(
        column: Int,
        verify: @MainActor (Search.Tab, Search.Tab, Browser, URL) -> Void
    ) async throws {
        let app = NSApplication.shared
        let policy = app.activationPolicy()
        app.setActivationPolicy(.prohibited)
        let browser = Browser(record: WindowRecord())
        let prefs = browser.prefs
        let saved = (prefs.sidebar, prefs.sideIcons, prefs.glass, prefs.glassStyle, prefs.splitView, TabHoverCard.wanted)
        (prefs.sidebar, prefs.sideIcons, prefs.glass, prefs.glassStyle, prefs.splitView, TabHoverCard.wanted) = (true, false, true, .liquid, true, true)
        let tab = Search.Tab(configuration: Web.configuration(space: browser.spaceID))
        let url = try XCTUnwrap(URL(string: "https://hover-\(UUID().uuidString).invalid/"))
        tab.setAddressOptimistically(url)
        browser.prepare(tab)
        browser.insert(tab, at: 0)
        let other = Search.Tab(configuration: Web.configuration(space: browser.spaceID))
        browser.prepare(other)
        browser.insert(other, at: 1)
        browser.select(other)

        let window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 900, height: 500),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        browser.window = window
        defer {
            TabHoverCard.hide()
            window.contentView = nil
            window.close()
            if let bookmark = browser.bookmarks.bookmark(for: url) { browser.bookmarks.remove(bookmark.id) }
            if tab.pin != nil { browser.unpin(tab) }
            browser.closeAll()
            (prefs.sidebar, prefs.sideIcons, prefs.glass, prefs.glassStyle, prefs.splitView, TabHoverCard.wanted) = saved
            app.setActivationPolicy(policy)
        }
        window.contentView = NSHostingView(rootView: Color.white
            .overlay(alignment: .topLeading) {
                Text("Tab").frame(width: 200, height: 32).modifier(TabHoverCard.Row(tab: tab, on: true))
            }
            .overlay { TabHoverCard.Layer(browser: browser) })
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(350))

        let card = await withCheckedContinuation { continuation in
            TabHoverCard.benchShow(tab, in: browser) { continuation.resume(returning: $0) }
        }
        XCTAssertNil(card["error"], "benchShow failed on column \(column): \(card["error"] ?? "")")
        let x = try XCTUnwrap(card["x"] as? CGFloat) + TabHoverCard.width * (CGFloat(column) + 0.5) / 3
        let bottom = try XCTUnwrap(card["y"] as? CGFloat) + XCTUnwrap(card["height"] as? CGFloat)
        let y = bottom - TabHoverCard.padding - 22
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            let event = try XCTUnwrap(NSEvent.mouseEvent(
                with: type, location: CGPoint(x: x, y: window.frame.height - y), modifierFlags: [],
                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                context: nil, eventNumber: 0, clickCount: 1, pressure: type == .leftMouseUp ? 0 : 1))
            app.postEvent(event, atStart: true)
            let queued = try XCTUnwrap(app.nextEvent(matching: .any, until: .distantPast, inMode: .default, dequeue: true))
            app.sendEvent(queued)
            try await Task.sleep(for: .milliseconds(60))
        }
        XCTAssertFalse(TabHoverCard.isShown)
        verify(tab, other, browser, url)
    }
}
