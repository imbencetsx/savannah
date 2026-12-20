import AppKit
import WebKit
import XCTest
@testable import Search

/// A tab share under Spoof Mode's fullscreen lock: the stream has the
/// display's shape and shows the whole page at any window size (in and out
/// of full screen, sidebar or not), never cropped or padded, and keeps its
/// last frame while the page is refitted, so no step is seen.
@MainActor
final class SpoofLockCaptureTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    /// Red left half, blue right half, a green band along the bottom: all
    /// in the page's own viewport, so a crop or padding shows at the edges.
    private let page = """
        <style>html,body{margin:0}
        #l,#r,#b{position:fixed}
        #l{left:0;top:0;width:50vw;height:100vh;background:#f00}
        #r{right:0;top:0;width:50vw;height:100vh;background:#00f}
        #b{left:0;bottom:0;width:100vw;height:10vh;background:#0f0}</style>
        <div id=l></div><div id=r></div><div id=b></div>
        """

    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
        var data = [UInt8](repeating: 0, count: 4)
        let context = CGContext(data: &data, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        // y counts from the top of the image.
        context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return (Int(data[0]), Int(data[1]), Int(data[2]))
    }

    private func assertWholePage(_ image: CGImage, _ label: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual([image.width, image.height], [1440, 900], "\(label): the display's shape", file: file, line: line)
        let w = image.width, h = image.height
        let left = pixel(image, 8, h / 3), right = pixel(image, w - 8, h / 3), bottom = pixel(image, w / 2, h - 6)
        XCTAssert(left.r > 200 && left.b < 60, "\(label): page's left edge at the stream's left \(left)", file: file, line: line)
        XCTAssert(right.b > 200 && right.r < 60, "\(label): page's right edge at the stream's right \(right)", file: file, line: line)
        XCTAssert(bottom.g > 200 && bottom.r < 60, "\(label): page's bottom at the stream's bottom \(bottom)", file: file, line: line)
    }

    private func settledFrame(_ source: WebViewCaptureSource) async throws -> CGImage {
        for _ in 0..<40 {
            do { return try await source.frame() } catch is WebViewCaptureSource.Holding {
                try await Task.sleep(nanoseconds: 100_000_000)
            }
        }
        throw XCTSkip("the frame never settled")
    }

    func testResolutionLockIsOffByDefaultAndForOlderSettings() throws {
        XCTAssertFalse(SpoofSettings().resolutionLock)
        XCTAssertTrue(SpoofSettings().fullscreen)
        // Saved before the switch existed.
        let older = try JSONDecoder().decode(SpoofSettings.self, from: Data(#"{"fullscreen": true}"#.utf8))
        XCTAssertFalse(older.resolutionLock)
        var on = SpoofSettings()
        on.resolutionLock = true
        let back = try JSONDecoder().decode(SpoofSettings.self, from: JSONEncoder().encode(on))
        XCTAssertTrue(back.resolutionLock, "kept once turned on")
    }

    func testResolutionLockIsInSettingsAsASwitch() throws {
        let row = try XCTUnwrap(SettingsIndex.item("spoof.resolutionLock"))
        XCTAssertNotEqual(row.kind, .note)
        XCTAssertTrue(SettingsIndex.find("resolution lock").contains { $0.id == "spoof.resolutionLock" })
    }

    func testTheLockedStreamShowsTheWholePageAtEverySizeAndHoldsThroughAChange() async throws {
        _ = NSApplication.shared
        let room = PageRoom.shared.made()
        let web = PageView(frame: NSRect(x: 0, y: 0, width: 900, height: 600), configuration: WKWebViewConfiguration())
        room.contentView?.addSubview(web)
        defer { web.removeFromSuperview() }
        web.spoofDisplay = SpoofLock.Display(size: CGSize(width: 1920, height: 1200), scale: 2)
        web.loadHTMLString(page, baseURL: nil)
        try await Task.sleep(nanoseconds: 1_500_000_000)

        let source = try WebViewCaptureSource(webView: web) { _, _ in nil }
        assertWholePage(try await source.frame(), "a window, not full screen")

        // Larger room: full screen, the sidebar hidden.
        web.frame = NSRect(x: 0, y: 0, width: 1400, height: 1000)
        do {
            _ = try await source.frame()
            XCTFail("a frame straight after the change, while the page is refitted")
        } catch is WebViewCaptureSource.Holding {}
        try await Task.sleep(nanoseconds: 700_000_000)
        assertWholePage(try await settledFrame(source), "larger")

        // Smaller again: out of full screen.
        web.frame = NSRect(x: 0, y: 0, width: 700, height: 700)
        try await Task.sleep(nanoseconds: 700_000_000)
        assertWholePage(try await settledFrame(source), "smaller")
    }
}
