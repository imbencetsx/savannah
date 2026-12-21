import XCTest
@testable import Search

/// The sidebar's ink on savannah's glass, with the desktop picture showing
/// through it (DesktopBehind).
@MainActor
final class DesktopBehindTests: XCTestCase {
    private let white = TabGlow.ThemeLook(stops: [[0.98, 1, 0.996, 1], [0.98, 1, 0.996, 1]], intensity: 0.6, translucency: 1)

    private func glass(desktop: Double?, clear: Double) -> TabGlow.Surface {
        .glass(colour: ExactColour.tint(clear: clear), desktop: desktop, clear: clear)
    }

    func testAWhiteSpaceOverALightPictureTakesDarkInk() {
        // The screenshot's: Transparency 0.92, a picture of mean grey 0.41.
        XCTAssertFalse(TabGlow.lit(white, appDark: true, surface: glass(desktop: 0.41, clear: 0.92)).sidebarDark)
        XCTAssertFalse(TabGlow.lit(white, appDark: true, surface: glass(desktop: 0.9, clear: 1)).sidebarDark)
    }

    func testOverADarkPictureTheInkStaysLight() {
        XCTAssertTrue(TabGlow.lit(white, appDark: true, surface: glass(desktop: 0.05, clear: 1)).sidebarDark)
    }

    func testOnlyTransparencyLetsThePictureThrough() {
        XCTAssertEqual(DesktopBehind.under(base: 0.16, desktop: 0.9, clear: 0), 0.16)
        XCTAssertEqual(DesktopBehind.under(base: 0.16, desktop: nil, clear: 1), 0.16)
        XCTAssertEqual(DesktopBehind.under(base: 0.16, desktop: 0.9, clear: 1), 0.16 + DesktopBehind.seen * 0.74, accuracy: 1e-9)
        XCTAssertEqual(TabGlow.Surface.glass(colour: 1).grey(dark: true), 0.16)
    }

    func testAPictureMacOSGuardsIsNeverRead() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        for folder in ["Desktop", "Documents", "Downloads", "Library/Mobile Documents/com~apple~CloudDocs"] {
            XCTAssertFalse(DesktopBehind.readable(home.appendingPathComponent(folder + "/sky.jpg")), folder)
        }
        XCTAssertFalse(DesktopBehind.readable(URL(fileURLWithPath: "/Volumes/Photos/sky.jpg")))
        XCTAssertTrue(DesktopBehind.readable(URL(fileURLWithPath: "/System/Library/Desktop Pictures/Sequoia.heic")))
        XCTAssertTrue(DesktopBehind.readable(home.appendingPathComponent("Library/Application Support/Walls/sky.jpg")))
        XCTAssertTrue(DesktopBehind.readable(home.appendingPathComponent("Pictures/sky.jpg")))
    }

    func testAPictureIsMeasured() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("desktop-behind-\(UUID()).png")
        defer { try? FileManager.default.removeItem(at: url) }
        let image = NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            NSColor(srgbRed: 0.8, green: 0.8, blue: 0.8, alpha: 1).setFill()
            rect.fill()
            return true
        }
        let rep = try XCTUnwrap(image.tiffRepresentation.flatMap(NSBitmapImageRep.init(data:)))
        try XCTUnwrap(rep.representation(using: .png, properties: [:])).write(to: url)
        XCTAssertEqual(try XCTUnwrap(DesktopBehind.measure(url)), 0.8, accuracy: 0.02)
    }
}
