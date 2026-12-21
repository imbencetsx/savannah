import ImageIO
import XCTest
@testable import Search

/// Settings' pictures (Showcases): each one a section or a choice asks for
/// is there in light and dark, and as sharp as it is shown.
@MainActor
final class ShowcasesTests: XCTestCase {
    private let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appendingPathComponent("../../../Showcases").standardizedFileURL

    private var heroes: [String] { SettingsPanel.Page.allCases.compactMap(Showcases.hero) }
    private var choices: [String] {
        ["look", "card-on", "card-off"]
            + TabsLayout.allCases.map { "layout-\($0.rawValue)" }
            + GlassChoice.allCases.map { "glass-\($0.rawValue)" }
            + TabHighlight.allCases.map { "lit-\($0.rawValue)" }
            + CardGap.choices.map { "gap-\(Int($0.points))" }
    }

    private func size(_ name: String, _ look: String) -> CGSize? {
        let url = folder.appendingPathComponent("\(name)-\(look).heic")
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let info = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? CGFloat, let height = info[kCGImagePropertyPixelHeight] as? CGFloat
        else { return nil }
        return CGSize(width: width, height: height)
    }

    func testEverySectionsPictureIsThereAndSharpInBothLooks() throws {
        XCTAssertEqual(Set(heroes).count, heroes.count, "no picture twice")
        for name in heroes {
            for look in ["light", "dark"] {
                let size = try XCTUnwrap(size(name, look), "\(name)-\(look)")
                XCTAssertGreaterThanOrEqual(size.width, SettingsHero.widest * 2, "\(name)-\(look)")
                XCTAssertEqual(size.width / size.height, SettingsHero.shape, accuracy: 0.02, "\(name)-\(look)")
            }
        }
    }

    func testEveryChoicesPictureIsThereAndSharpInBothLooks() throws {
        for name in choices {
            for look in ["light", "dark"] {
                let size = try XCTUnwrap(size(name, look), "\(name)-\(look)")
                XCTAssertGreaterThanOrEqual(size.width, 400, "\(name)-\(look)")
                XCTAssertEqual(size.width / size.height, 1.6, accuracy: 0.02, "\(name)-\(look)")
            }
        }
    }

    func testNoPictureIsShippedThatNothingShows() throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".heic") }
        let shown = Set((heroes + choices).flatMap { ["\($0)-light.heic", "\($0)-dark.heic"] })
        XCTAssertEqual(Set(files).subtracting(shown), [])
    }

    func testChoicesShareTheirLines() {
        XCTAssertEqual(BigPictures<Int>.columns(2), 2)
        XCTAssertEqual(BigPictures<Int>.columns(3), 3)
        XCTAssertEqual(BigPictures<Int>.columns(4), 2)
    }
}
