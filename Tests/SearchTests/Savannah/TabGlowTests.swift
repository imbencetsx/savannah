import XCTest
@testable import Search

/// The tab you're on lit as Ardia lights it (TabGlow.swift, TabGlowColour.swift).
final class TabGlowTests: XCTestCase {
    func testItsShape() {
        XCTAssertEqual(TabGlow.hairline, 0.5)
        XCTAssertEqual(TabGlow.glowDrop, 0.5)
        XCTAssertEqual(TabGlow.corner(height: 28), 28 / 3, accuracy: 1e-9)
        XCTAssertEqual(TabGlow.corner(height: 40), 10, "at most 10")
    }

    @MainActor func testItsSettingFollowsSoftSidebarUntilSet() throws {
        let before = Store.settings.object(forKey: TabGlow.key)
        defer { Store.settings.set(before, forKey: TabGlow.key) }
        Store.settings.removeObject(forKey: TabGlow.key)
        XCTAssertEqual(TabGlow.wanted, ArdiaLook.wanted)
        TabGlow.wanted = !ArdiaLook.wanted
        XCTAssertNotEqual(TabGlow.wanted, ArdiaLook.wanted)

        let ids = SettingsIndex.items.map(\.id)
        let liquid = try XCTUnwrap(ids.firstIndex(of: "tabs.liquid"))
        XCTAssertEqual(ids.firstIndex(of: TabGlow.key), liquid + 1, "beside the Liquid Glass tab it stands in for")
        XCTAssertTrue(SavannahSettingsControl.draws(TabGlow.key))
    }

    /// Every colour as Ardia's own code lights it, to the byte, and where
    /// savannah goes past it, as consistent: Tests/savannah/ardia-tab-check
    /// runs Ardia's ardia-theme crate over greys, twelve hues at six tones,
    /// two- and three-colour gradients, at three Intensities and two
    /// Pass-through blurs, on a dark Mac and a light one.
    ///
    /// savannah's own, past Ardia: on a light sidebar the lit title keeps
    /// the sidebar's ink, its fill turned under it as Ardia does in dark; a
    /// fill that reads but hardly shows goes on up; a hover too faint to
    /// see is lifted. Everywhere: the lit title is the
    /// sidebar's ink and reads at 4.5 : 1, and the lit row shows.
    func testEveryColourAsArdiasOwnCode() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("savannah/ardia-tab-check/ardia-tabs.json")
        let data = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        let looks = data["looks"] as! [[Any]]
        XCTAssertGreaterThan(looks.count, 1000)
        typealias C = TabGlow.RGBA
        func hex(_ c: C) -> String { c.bytes.map { String(format: "%02X", $0) }.joined() }
        func colour(_ s: String) -> C {
            let v = UInt32(s, radix: 16)!
            return C(bytes: [UInt8(v >> 24), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)])
        }
        var wrong = 0, own = 0
        func fail(_ what: String) {
            wrong += 1
            if wrong <= 12 { XCTFail(what) }
        }
        for look in looks {
            let stops = (look[0] as! [String]).map { hex -> [Double] in
                let v = UInt32(hex, radix: 16)!
                return [Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255, 1]
            }
            let appDark = look[4] as! Bool
            let lit = TabGlow.lit(TabGlow.ThemeLook(stops: stops, intensity: (look[2] as! NSNumber).doubleValue,
                                                    translucency: (look[3] as! NSNumber).doubleValue,
                                                    angle: (look[1] as! NSNumber).doubleValue), appDark: appDark)
            let o = look[5] as! [Any]
            let name = "\(look[0]) \(look[1]) i\(look[2]) t\(look[3]) dark \(appDark)"
            // The sidebar as Ardia has it: dark or light, taken down, its
            // ink, its colour at both ends, the hairline and the glow.
            let same: [(String, String, String)] = [
                ("dark", String(lit.dark), String(o[0] as! Bool)),
                ("darkened", String(lit.darkened), String(o[1] as! Bool)),
                ("sidebar ink", String(lit.sidebarDark), String(o[2] as! Bool)),
                ("tint", lit.tint.map(hex).joined(separator: " "), "\(o[3] as! String) \(o[4] as! String)"),
                ("hairline", hex(lit.borderTop) + hex(lit.borderBottom), (o[8] as! String) + (o[9] as! String)),
                ("glow", hex(lit.shadow) + String(lit.shadowRadius), (o[10] as! String) + String((o[11] as! NSNumber).floatValue)),
            ]
            for (what, mine, theirs) in same where mine != theirs { fail("\(name) \(what): mine \(mine), Ardia \(theirs)") }

            let sidebarInk: C = lit.sidebarDark ? .white : .black
            let ardiaFill = colour(o[5] as! String), ardiaTitle = colour(o[6] as! String), ardiaHover = colour(o[7] as! String)
            let ardiaKeepsOneInk = ardiaTitle == sidebarInk
            if ardiaKeepsOneInk, TabGlow.reads(ardiaFill, ink: sidebarInk, lit.tint),
               TabGlow.lightnessDelta(ardiaFill, lit.tint) >= TabGlow.minSelectionLightness {
                if hex(lit.fill) != hex(ardiaFill) { fail("\(name) fill: mine \(hex(lit.fill)), Ardia \(hex(ardiaFill))") }
            } else {
                own += 1
            }
            if hex(lit.hover) != hex(ardiaHover), TabGlow.lightnessDelta(ardiaHover, lit.tint) >= TabGlow.leastHover {
                fail("\(name) hover: mine \(hex(lit.hover)), Ardia \(hex(ardiaHover)), which shows")
            }

            // One ink in the sidebar, reading on the lit row, which shows.
            if hex(lit.ink) != hex(sidebarInk) { fail("\(name): the lit title \(hex(lit.ink)) among \(hex(sidebarInk)) ones") }
            let worst = lit.tint.map { lit.ink.contrast(TabGlow.backdropOver(lit.fill, $0)) }.min()!
            if worst < TabGlow.sidebarTextContrast { fail("\(name): the lit title reads at \(worst)") }
            // It shows, unless the sidebar's two ends are too far apart
            // for any fill to show on both and still read (white running to
            // a deep red, say): then the hairline and the glow mark it.
            let ends = lit.tint.map(\.lightness)
            if abs(ends[0] - ends[1]) < 0.25, TabGlow.lightnessDelta(lit.fill, lit.tint) < TabGlow.minSelectionLightness {
                fail("\(name): the lit row hardly shows (\(hex(lit.fill)))")
            }
        }
        XCTAssertEqual(wrong, 0, "of \(looks.count)")
        XCTAssertLessThan(own, looks.count / 5, "savannah goes past Ardia only where it mixes inks or hardly shows")

        for plain in data["plain"] as! [[Any]] {
            let lit = TabGlow.plainLit(appDark: plain[0] as! Bool), o = plain[1] as! [Any]
            XCTAssertEqual([lit.fill, lit.ink, lit.hover, lit.borderTop, lit.borderBottom, lit.shadow].map(hex),
                           (5...10).map { o[$0] as! String }, "no colour, dark \(plain[0])")
        }
    }

    /// On every surface the sidebar may lie on, every colour of the check's
    /// in both appearances: one ink, the lit title reading at 4.5 : 1, the
    /// quiet ink too, the lit row and the hover showing.
    func testOneInkThatReadsOnEverySurface() throws {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("savannah/ardia-tab-check/ardia-tabs.json")
        let data = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        var wrong = 0
        func check(_ lit: TabGlow.Lit, _ name: String) {
            func fail(_ what: String) { wrong += 1; if wrong <= 10 { XCTFail("\(name): \(what)") } }
            let ink: TabGlow.RGBA = lit.sidebarDark ? .white : .black
            if lit.ink.bytes != ink.bytes { fail("a lit title of the other ink") }
            let over = lit.tint.map { TabGlow.backdropOver(lit.fill, $0) }
            if over.map({ lit.ink.contrast($0) }).min()! < TabGlow.sidebarTextContrast { fail("the lit title hardly reads") }
            let best = min(TabGlow.sidebarTextContrast, lit.tint.map { ink.contrast($0.opaque) }.min()!)
            if lit.tint.map({ TabGlow.backdropOver(lit.quiet, $0).contrast($0.opaque) }).min()! < best - 0.01 {
                fail("the quiet ink hardly reads")
            }
            let ends = lit.tint.map(\.lightness)
            if abs(ends[0] - ends[1]) < 0.25 {
                if TabGlow.lightnessDelta(lit.fill, lit.tint) < TabGlow.minSelectionLightness { fail("the lit row hardly shows") }
                if TabGlow.lightnessDelta(lit.hover, lit.tint) < TabGlow.leastHover { fail("the hover hardly shows") }
            }
        }
        let surfaces: [TabGlow.Surface] = [.smoky, .glass(colour: 0.3), .glass(colour: 0.65), .glass(colour: 1), .solid(colour: 1),
                                           .glass(colour: 0.3, desktop: 0.9, clear: 1), .glass(colour: 0.3, desktop: 0.05, clear: 1)]
        for look in data["looks"] as! [[Any]] where (look[2] as! NSNumber).doubleValue == 0.6 {
            let stops = (look[0] as! [String]).map { hex -> [Double] in
                let v = UInt32(hex, radix: 16)!
                return [Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255, 1]
            }
            let theme = TabGlow.ThemeLook(stops: stops, intensity: 0.6, translucency: (look[3] as! NSNumber).doubleValue,
                                          angle: (look[1] as! NSNumber).doubleValue)
            for surface in surfaces {
                check(TabGlow.lit(theme, appDark: look[4] as! Bool, surface: surface), "\(look[0]) \(surface) dark \(look[4])")
            }
        }
        for surface in surfaces {
            for dark in [true, false] {
                let lit = TabGlow.plainLit(appDark: dark, surface: surface)
                let tint = [TabGlow.RGBA(unit: Array(repeating: surface.grey(dark: dark, plain: true), count: 3))]
                XCTAssertGreaterThanOrEqual(TabGlow.lightnessDelta(lit.hover, tint), TabGlow.leastHover, "no colour, \(surface), dark \(dark)")
            }
        }
        XCTAssertEqual(wrong, 0)
    }

    /// The space in front of you as Ardia showed it on a dark Mac: white at
    /// Intensity 0.6, the sidebar grey and its lit row white at 0.24 under
    /// a black title, with the light appearance's hairline and glow.
    func testAWhiteSpaceOnADarkMac() {
        let lit = TabGlow.lit(TabGlow.ThemeLook(stops: [[1, 1, 1, 1]], intensity: 0.6, translucency: 1), appDark: true)
        XCTAssertTrue(lit.dark)
        XCTAssertFalse(lit.sidebarDark)
        XCTAssertEqual(lit.fill.bytes, [255, 255, 255, 61])
        XCTAssertEqual(lit.ink, .black)
        XCTAssertEqual(lit.shadow.bytes, [0, 0, 0, 31])
    }
}
