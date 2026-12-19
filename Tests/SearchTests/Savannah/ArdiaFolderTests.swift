import XCTest
@testable import Search

/// A pin folder as Ardia draws it and works it (ArdiaFolder.swift).
final class ArdiaFolderTests: XCTestCase {
    typealias C = TabGlow.RGBA

    private func hex(_ c: C) -> String { c.bytes.map { String(format: "%02X", $0) }.joined() }

    private func fixture() throws -> [String: Any] {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("savannah/ardia-tab-check/ardia-tabs.json")
        return try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
    }

    private func palette(_ p: ArdiaFolder.Palette) -> [String] { [p.stroke, p.face, p.insideTop, p.insideBottom].map(hex) }

    /// The folder's colours for every look, as Ardia's own folder_palette
    /// works them out on its sidebar, to the byte: the theme's hue, the
    /// outline toned until it reads at 3.3 : 1, the face and inside from it.
    func testEveryFoldersColoursAsArdiasOwnCode() throws {
        let data = try fixture()
        let looks = data["looks"] as! [[Any]]
        var wrong = 0
        for look in looks {
            let stops = (look[0] as! [String]).map { hex -> [Double] in
                let v = UInt32(hex, radix: 16)!
                return [Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255, 1]
            }
            let appDark = look[4] as! Bool
            let lit = TabGlow.lit(TabGlow.ThemeLook(stops: stops, intensity: (look[2] as! NSNumber).doubleValue,
                                                    translucency: (look[3] as! NSNumber).doubleValue,
                                                    angle: (look[1] as! NSNumber).doubleValue), appDark: appDark)
            let ardia = (look[5] as! [Any]).last as! [String]
            let mine = palette(lit.folder) + [hex(lit.accent)]
            if mine != ardia {
                wrong += 1
                if wrong <= 10 { XCTFail("\(look[0]) \(look[1]) i\(look[2]) t\(look[3]) dark \(appDark): \(mine) is not Ardia's \(ardia)") }
            }
        }
        XCTAssertEqual(wrong, 0, "of \(looks.count)")

        for plain in data["plain"] as! [[Any]] {
            let appDark = plain[0] as! Bool
            let lit = TabGlow.plainLit(appDark: appDark)
            let ardia = (plain[1] as! [Any]).last as! [String]
            XCTAssertEqual(palette(lit.folder), Array(ardia.prefix(4)), "plain, dark \(appDark)")
            XCTAssertEqual(hex(lit.accent), ardia[4])
        }
        for neutral in data["neutralFolders"] as! [[Any]] {
            XCTAssertEqual(palette(ArdiaFolder.neutralPalette(dark: neutral[0] as! Bool)), neutral[1] as! [String])
        }
    }

    /// On every sidebar savannah draws, the folder's outline reads.
    func testItsOutlineReadsOnEverySurface() {
        for colour in [[1.0, 1, 1, 1], [0, 0, 0, 1], [0.26, 0.52, 0.96, 1], [0.9, 0.3, 0.3, 1], [1, 0.9, 0.4, 1]] {
            for surface: TabGlow.Surface in [.smoky, .glass(colour: 0.3), .glass(colour: 1), .solid(colour: 1)] {
                for appDark in [true, false] {
                    let lit = TabGlow.lit(TabGlow.ThemeLook(stops: [colour], intensity: 0.6, translucency: 1),
                                          appDark: appDark, surface: surface)
                    for end in lit.tint {
                        XCTAssertGreaterThanOrEqual(lit.folder.stroke.contrast(end), 3.2, "\(colour) \(surface) dark \(appDark)")
                    }
                }
            }
            for surface: TabGlow.Surface in [.smoky, .glass(colour: 0.5), .solid(colour: 1)] {
                for appDark in [true, false] {
                    let lit = TabGlow.plainLit(appDark: appDark, surface: surface)
                    for end in lit.tint { XCTAssertGreaterThanOrEqual(lit.folder.stroke.contrast(end), 3.2) }
                }
            }
        }
    }

    /// Its shape: Ardia's points, a full swing in 200 ms on a smoothstep,
    /// ajar at 0.3; the chevron and box in Ardia's sizes.
    func testItsShape() {
        XCTAssertEqual(ArdiaFolder.smoothstep(0), 0)
        XCTAssertEqual(ArdiaFolder.smoothstep(1), 1)
        XCTAssertEqual(ArdiaFolder.smoothstep(0.5), 0.5, accuracy: 1e-9)
        XCTAssertEqual(ArdiaFolder.blend(ArdiaFolder.frontClosed, ArdiaFolder.frontOpen, 1)[1], CGPoint(x: 106.65, y: 43))
        XCTAssertEqual(ArdiaFolder.opening, 0.2)
        XCTAssertEqual(ArdiaFolder.ajar, 0.3)
        XCTAssertEqual(ArdiaFolder.indent, 16)
        XCTAssertEqual(ArdiaFolder.boxCorner, 12)
        XCTAssertEqual(ArdiaFolder.corner, 11.5)
        XCTAssertFalse(ArdiaFolder.rounded(ArdiaFolder.rearClosed, radius: 8, map: { $0 }).isEmpty)
    }

    /// The box a line lights: a heading its own folder's, a pin its
    /// folder's, round the heading and all it holds; a pin at the top none.
    func testTheBoxRoundAFolder() {
        let (a, b) = (UUID(), UUID())
        let lines: [ArdiaFolder.Line] = [
            .init(folder: nil, depth: 0, step: 37),
            .init(folder: a, depth: 0, step: 37),
            .init(folder: nil, depth: 1, step: 37),
            .init(folder: b, depth: 1, step: 37),
            .init(folder: nil, depth: 2, step: 37),
            .init(folder: nil, depth: 1, step: 37),
            .init(folder: nil, depth: 0, step: 37),
        ]
        XCTAssertNil(ArdiaFolder.folder(at: 0, in: lines))
        XCTAssertEqual(ArdiaFolder.folder(at: 1, in: lines), 1)
        XCTAssertEqual(ArdiaFolder.folder(at: 2, in: lines), 1)
        XCTAssertEqual(ArdiaFolder.folder(at: 4, in: lines), 3)
        XCTAssertEqual(ArdiaFolder.folder(at: 5, in: lines), 1)
        XCTAssertNil(ArdiaFolder.folder(at: 6, in: lines))
        XCTAssertEqual(ArdiaFolder.span(of: 1, in: lines), 1...5)
        XCTAssertEqual(ArdiaFolder.span(of: 3, in: lines), 3...4)
        XCTAssertEqual(ArdiaFolder.line(atY: 0, in: lines), 0)
        XCTAssertEqual(ArdiaFolder.line(atY: 36.9, in: lines), 0, "the gap after a line is its own")
        XCTAssertEqual(ArdiaFolder.line(atY: 37, in: lines), 1)
        XCTAssertNil(ArdiaFolder.line(atY: 37 * 7, in: lines))
        XCTAssertEqual(ArdiaFolder.folder(under: CGPoint(x: 40, y: 37 * 4 + 5), in: lines), b)
        XCTAssertEqual(ArdiaFolder.folder(under: CGPoint(x: 8, y: 37 * 4 + 5), in: lines), a, "in Docs's gutter: Work's")
        XCTAssertNil(ArdiaFolder.folder(under: CGPoint(x: 40, y: 5), in: lines))
    }

    /// One ink in a sidebar, even black to white: the lit title is the
    /// sidebar's, its fill turned until it reads (savannah's).
    func testOneTitleInkOnAnyGradient() {
        for stops in [[[0.0, 0, 0, 1], [1, 1, 1, 1]], [[1.0, 1, 1, 1], [0, 0, 0, 1]], [[1.0, 0.9, 0.3, 1], [0.1, 0.1, 0.4, 1]]] {
            for surface: TabGlow.Surface in [.smoky, .glass(colour: 1), .solid(colour: 1)] {
                for appDark in [true, false] {
                    let lit = TabGlow.lit(TabGlow.ThemeLook(stops: stops, intensity: 1, translucency: 0), appDark: appDark, surface: surface)
                    XCTAssertEqual(lit.ink, lit.sidebarDark ? .white : .black, "\(stops) \(surface) \(appDark)")
                    for end in lit.tint {
                        XCTAssertGreaterThanOrEqual(lit.ink.contrast(TabGlow.backdropOver(lit.fill, end)), 4.49, "\(stops) \(surface) \(appDark)")
                    }
                }
            }
        }
    }

    /// `group_title_color`.
    func testItsTitle() {
        XCTAssertEqual(ArdiaFolder.titleColour(dark: true, highContrast: false), .white)
        XCTAssertEqual(ArdiaFolder.titleColour(dark: false, highContrast: true), Color(.sRGB, white: 0, opacity: 1))
    }
}

import SwiftUI
