import SwiftUI

// [savannah] Ported from Ardia (github.com/ardia-browser/ardia), Copyright 2026
// Mantra Patel, Apache License 2.0.
// [savannah] A pin folder as Ardia draws one and works it
// (github.com/ardia-browser/ardia, 0.3.0 at 5d824be, crates/ardia-ui/src/
// sidebar): the folder its own drawing (group_list/folder_art.rs), its back
// and front leaning open over 200 ms on a smoothstep, ajar while folded with
// the page you are on still under it; its colours from the space's own
// (FolderStyle Profile: the theme's `power_up_hue`), its outline toned until
// it reads at 3.3 : 1 on the sidebar. The name in full ink at medium weight,
// a half-ink chevron after it (chevron.rs, glyphs.rs), turning on the fold's
// 150 ms. No ground under the heading: the pointer over a folder or what it
// holds lights a box round the lot (group_list.rs `group_box`, fading over
// 100 ms), and a folder with pages awake shows a minus that puts them down
// (`close_control`, Unload). Tests/savannah/ardia-tab-check writes the
// palette Ardia's code gives for every look; ArdiaFolderTests holds this to it.
enum ArdiaFolder {
    // MARK: - the palette (folder_art.rs)

    typealias Rgb = [Double]

    static let outlineContrast = 3.3
    static let outlineStep = 0.01

    struct InkSide {
        let outlineStart, outlineEnd, outlineChroma, pastelChroma, pastelChromaMax: Double
        let face, faceChroma, faceChromaMax, insideTop, insideBottom: Double
    }

    static let lightInk = InkSide(outlineStart: 0.62, outlineEnd: 0.2, outlineChroma: 1, pastelChroma: 2, pastelChromaMax: 0.1,
                                  face: 0.94, faceChroma: 0.6, faceChromaMax: 0.05, insideTop: 0.3, insideBottom: 0.55)
    static let darkInk = InkSide(outlineStart: 0.8, outlineEnd: 0.98, outlineChroma: 0.75, pastelChroma: 0, pastelChromaMax: 0,
                                 face: 0.32, faceChroma: 0.5, faceChromaMax: 0.05, insideTop: 0.45, insideBottom: 0.2)
    static func ink(_ dark: Bool) -> InkSide { dark ? darkInk : lightInk }

    /// group_palette.rs.
    static let neutralLight: Rgb = [0x6E, 0x6E, 0x73].map { Double($0) / 255 }
    static let faceDark: Rgb = [0x21, 0x1E, 0x29].map { Double($0) / 255 }
    static let insideDark: Rgb = [0x15, 0x12, 0x1E].map { Double($0) / 255 }

    struct Palette: Equatable {
        var stroke, face, insideTop, insideBottom: TabGlow.RGBA
    }

    static func quantize(_ rgb: Rgb) -> Rgb { rgb.map { (min(max($0, 0), 1) * 255).rounded() / 255 } }
    static func of(_ c: TabGlow.RGBA) -> Rgb { quantize([Double(c.r), Double(c.g), Double(c.b)]) }
    static func colour(_ rgb: Rgb) -> TabGlow.RGBA {
        let q = quantize(rgb)
        return TabGlow.RGBA(r: Swift.Float(q[0]), g: Swift.Float(q[1]), b: Swift.Float(q[2]), a: 1)
    }
    static func mix(_ a: Rgb, _ b: Rgb, _ t: Double) -> Rgb { quantize((0..<3).map { a[$0] + (b[$0] - a[$0]) * t }) }

    static func luminance(_ rgb: Rgb) -> Double {
        func channel(_ s: Double) -> Double { s <= 0.03928 ? s / 12.92 : pow((s + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(rgb[0]) + 0.7152 * channel(rgb[1]) + 0.0722 * channel(rgb[2])
    }

    static func contrast(_ a: Rgb, _ b: Rgb) -> Double {
        let (la, lb) = (luminance(a), luminance(b))
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    struct Lch { var l, c, h: Double }

    static func lch(_ rgb: Rgb) -> Lch {
        let lab = ArdiaColour.oklab(rgb)
        return Lch(l: lab[0], c: hypot(lab[1], lab[2]), h: atan2(lab[2], lab[1]))
    }

    static func inGamut(_ rgb: Rgb) -> Bool { rgb.allSatisfy { $0 >= -1e-4 && $0 <= 1 + 1e-4 } }

    static func rgb(_ p: Lch) -> Rgb {
        func at(_ chroma: Double) -> Rgb { ArdiaColour.fromOklab([p.l, chroma * cos(p.h), chroma * sin(p.h)]) }
        var (low, high) = (0.0, p.c)
        if inGamut(at(p.c)) {
            low = p.c
        } else {
            for _ in 0..<16 {
                let mid = (low + high) / 2
                if inGamut(at(mid)) { low = mid } else { high = mid }
            }
        }
        return quantize(at(low))
    }

    static func worstContrast(_ rgb: Rgb, _ backdrops: [Rgb]) -> Double {
        backdrops.map { contrast(rgb, $0) }.reduce(.infinity, min)
    }

    static func outlineChroma(_ tint: Lch, _ side: InkSide) -> Double {
        max(tint.c * side.outlineChroma, min(tint.c * side.pastelChroma, side.pastelChromaMax))
    }

    static func outlineStart(_ tint: Lch, dark: Bool) -> Double {
        dark ? max(tint.l, darkInk.outlineStart) : min(tint.l, lightInk.outlineStart)
    }

    struct Outline { var dark: Bool; var stroke: Rgb; var contrast: Double }

    static func outline(_ tintRgb: Rgb, dark: Bool, _ backdrops: [Rgb]) -> Outline {
        let side = ink(dark)
        let tint = lch(tintRgb)
        let c = outlineChroma(tint, side)
        let start = outlineStart(tint, dark: dark)
        var l = start
        var stroke = start == tint.l ? tintRgb : rgb(Lch(l: l, c: c, h: tint.h))
        var reads = backdrops.isEmpty ? .infinity : worstContrast(stroke, backdrops)
        while reads < outlineContrast && (dark ? l < side.outlineEnd : l > side.outlineEnd) {
            l += dark ? outlineStep : -outlineStep
            stroke = rgb(Lch(l: l, c: c, h: tint.h))
            reads = worstContrast(stroke, backdrops)
        }
        return Outline(dark: dark, stroke: stroke, contrast: reads)
    }

    static func faceIsDark(_ l: Double) -> Bool { l >= (lightInk.outlineStart + darkInk.outlineStart) / 2 }

    static func nearestOutline(_ tintRgb: Rgb, dark: Bool, _ backdrops: [Rgb]) -> Outline? {
        let tint = lch(tintRgb)
        let start = outlineStart(tint, dark: dark)
        let c = outlineChroma(tint, ink(dark))
        var k = 1
        while Double(k) * outlineStep <= 1 {
            for l in [start - Double(k) * outlineStep, start + Double(k) * outlineStep] where (0...1).contains(l) {
                let stroke = rgb(Lch(l: l, c: c, h: tint.h))
                let reads = worstContrast(stroke, backdrops)
                if reads >= outlineContrast { return Outline(dark: faceIsDark(l), stroke: stroke, contrast: reads) }
            }
            k += 1
        }
        let greys = (0...255).map { v -> (Rgb, Double, Int) in
            let g = Double(v) / 255
            return ([g, g, g], lch([g, g, g]).l, v)
        }.sorted { a, b in
            let (x, y) = (abs(a.1 - start), abs(b.1 - start))
            return x != y ? x < y : a.2 < b.2
        }
        for (grey, l, _) in greys {
            let reads = worstContrast(grey, backdrops)
            if reads >= outlineContrast { return Outline(dark: faceIsDark(l), stroke: grey, contrast: reads) }
        }
        return nil
    }

    static func legibleOutline(_ tint: Rgb, dark: Bool, _ backdrops: [Rgb]) -> Outline {
        let preferred = outline(tint, dark: dark, backdrops)
        if preferred.contrast >= outlineContrast { return preferred }
        let opposite = outline(tint, dark: !dark, backdrops)
        if opposite.contrast >= outlineContrast { return opposite }
        if let nearest = nearestOutline(tint, dark: dark, backdrops) { return nearest }
        return opposite.contrast > preferred.contrast ? opposite : preferred
    }

    static func neutralPalette(dark: Bool) -> Palette {
        let white: Rgb = [1, 1, 1]
        let p: [Rgb]
        if dark {
            p = [mix(white, white, 0.64), mix(faceDark, white, 0.12), mix(faceDark, white, 0.4), mix(insideDark, white, 0.24)]
        } else {
            let tint = neutralLight
            p = [tint, mix(white, tint, 0.06), mix(white, tint, 0.34), mix(white, tint, 0.64)]
        }
        return Palette(stroke: colour(p[0]), face: colour(p[1]), insideTop: colour(p[2]), insideBottom: colour(p[3]))
    }

    /// `folder_palette`: a folder of TINT's colour, else the theme's, on
    /// the sidebar at BACKDROPS.
    static func palette(tint groupTint: TabGlow.RGBA?, dark: Bool, profileTint: TabGlow.RGBA,
                        neutral: Bool = false, backdrops: [TabGlow.RGBA]) -> Palette {
        if groupTint == nil && neutral { return neutralPalette(dark: dark) }
        let tintRgb = of(groupTint ?? profileTint)
        let backdrops = backdrops.map(of)
        let tint = lch(tintRgb)
        let outline = legibleOutline(tintRgb, dark: dark, backdrops)
        let side = ink(outline.dark)
        let face = rgb(Lch(l: side.face, c: min(tint.c * side.faceChroma, side.faceChromaMax), h: tint.h))
        return Palette(stroke: colour(outline.stroke), face: colour(face),
                       insideTop: colour(mix(face, outline.stroke, side.insideTop)),
                       insideBottom: colour(mix(face, outline.stroke, side.insideBottom)))
    }

    // MARK: - the drawing (folder_art.rs)

    static let rearClosed = points([(26, 88), (26, 21), (30, 18), (54, 18), (66, 26), (92, 26), (96, 30), (96, 88)])
    static let rearOpen = points([(31, 88), (15, 31), (19, 28), (37, 28), (47, 34), (67, 34), (71, 38), (91, 88)])
    static let frontClosed = points([(26, 36), (96, 36), (96, 88), (26, 88)])
    static let frontOpen = points([(48.61, 43), (106.65, 43), (91, 88), (31, 88)])
    static func points(_ xy: [(CGFloat, CGFloat)]) -> [CGPoint] { xy.map { CGPoint(x: $0.0, y: $0.1) } }
    static let rearCorner: CGFloat = 8
    static let frontCorner: CGFloat = 9
    static let strokeWidth: CGFloat = 8
    static let closedCentre = CGPoint(x: 61, y: 53)
    static let unitsPerSide: CGFloat = 81
    /// FOLDER_OPEN, motion's MEDIUM; and how far a folded folder holding
    /// the page you are on stands open.
    static let opening: Double = 0.2
    static let ajar: Double = 0.3

    static func smoothstep(_ t: Double) -> Double {
        let t = min(max(t, 0), 1)
        return t * t * (3 - 2 * t)
    }

    static func blend(_ a: [CGPoint], _ b: [CGPoint], _ u: CGFloat) -> [CGPoint] {
        zip(a, b).map { CGPoint(x: $0.x + ($1.x - $0.x) * u, y: $0.y + ($1.y - $0.y) * u) }
    }

    /// `rounded_path`: each corner cut a third of its sides at most, and
    /// rounded on a quadratic through it.
    static func rounded(_ points: [CGPoint], radius: CGFloat, map: (CGPoint) -> CGPoint) -> Path {
        var path = Path()
        let n = points.count
        for (i, v) in points.enumerated() {
            let prev = points[(i + n - 1) % n], next = points[(i + 1) % n]
            let d1 = hypot(prev.x - v.x, prev.y - v.y), d2 = hypot(next.x - v.x, next.y - v.y)
            guard d1 > 0, d2 > 0 else { continue }
            let a = min(radius, d1 / 3) / d1, b = min(radius, d2 / 3) / d2
            let before = CGPoint(x: v.x + (prev.x - v.x) * a, y: v.y + (prev.y - v.y) * a)
            let after = CGPoint(x: v.x + (next.x - v.x) * b, y: v.y + (next.y - v.y) * b)
            if path.isEmpty { path.move(to: map(before)) } else { path.addLine(to: map(before)) }
            path.addQuadCurve(to: map(after), control: map(v))
        }
        path.closeSubpath()
        return path
    }

    /// The folder at PROGRESS open (0 shut, 1 open), drawn in a square.
    struct Art: View, Animatable {
        var progress: Double
        let palette: Palette

        var animatableData: Double {
            get { progress }
            set { progress = newValue }
        }

        var body: some View {
            Canvas { context, size in
                let side = min(size.width, size.height) / 1.5
                guard side > 0 else { return }
                let unit = side / ArdiaFolder.unitsPerSide
                let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                let map = { (p: CGPoint) in
                    CGPoint(x: centre.x + (p.x - ArdiaFolder.closedCentre.x) * unit,
                            y: centre.y + (p.y - ArdiaFolder.closedCentre.y) * unit)
                }
                let u = CGFloat(ArdiaFolder.smoothstep(progress))
                let rear = ArdiaFolder.rounded(ArdiaFolder.blend(ArdiaFolder.rearClosed, ArdiaFolder.rearOpen, u),
                                               radius: ArdiaFolder.rearCorner, map: map)
                let front = ArdiaFolder.rounded(ArdiaFolder.blend(ArdiaFolder.frontClosed, ArdiaFolder.frontOpen, u),
                                                radius: ArdiaFolder.frontCorner, map: map)
                let line = StrokeStyle(lineWidth: ArdiaFolder.strokeWidth * unit, lineJoin: .round)
                let box = rear.boundingRect
                context.fill(rear, with: .linearGradient(Gradient(colors: [palette.insideTop.color, palette.insideBottom.color]),
                                                         startPoint: CGPoint(x: box.midX, y: box.minY),
                                                         endPoint: CGPoint(x: box.midX, y: box.maxY)))
                context.stroke(rear, with: .color(palette.stroke.color), style: line)
                context.fill(front, with: .color(palette.face.color))
                context.stroke(front, with: .color(palette.stroke.color), style: line)
            }
            .allowsHitTesting(false)
        }
    }

    /// The folder leaning to TARGET as Ardia's FolderState does: shown as
    /// it is the first time, then moving at a full swing's 200 ms for the
    /// whole of it, a part of that for a part.
    struct Folder: View {
        let target: Double
        let palette: Palette
        let side: CGFloat
        @State private var was: Double?
        @Environment(\.accessibilityReduceMotion) private var still

        var body: some View {
            // Drawn past its square, as Ardia's paints into the row: the
            // open front reaches beyond it.
            Color.clear
                .frame(width: side, height: side)
                .overlay { Art(progress: target, palette: palette).frame(width: side * 1.5, height: side * 1.5) }
                .animation(still ? nil : .linear(duration: ArdiaFolder.opening * abs(target - (was ?? target))), value: target)
                .onAppear { was = target }
                .onChange(of: target) { _, now in was = now }
        }
    }

    // MARK: - the heading

    /// `group_title_color`: full ink dark, black at 0.85 light (full with
    /// high contrast text).
    static func titleColour(dark: Bool, highContrast: Bool) -> Color {
        if dark { return .white }
        return Color(.sRGB, white: 0, opacity: highContrast ? 1 : 217.0 / 255)
    }

    /// group_list.rs: ROW_CONTENT_LEFT, ROW_TRAILING, DIA_ROW_TITLE_GAP,
    /// TITLE_FADE_GAP, CHEVRON_BOX, GROUP_INNER_RADIUS.
    static let contentLeft: CGFloat = 9
    static let trailing: CGFloat = 6
    static let titleGap: CGFloat = 7
    static let chevronGap: CGFloat = 4
    static let chevronBox: CGFloat = 10
    static let corner: CGFloat = 11.5

    /// The fold's turn of the chevron (motion.rs FOLD, BASE, on
    /// EASE_OUT_STRONG).
    static let fold = Animation.timingCurve(0.33, 1, 0.68, 1, duration: 0.15)

    /// glyphs.rs CHEVRON_DOWN: down open, turned a quarter back shut.
    struct Chevron: View {
        let open: Bool
        let colour: Color

        var body: some View {
            Path { p in
                p.move(to: CGPoint(x: 1.7, y: 3.4))
                p.addLine(to: CGPoint(x: 5, y: 6.7))
                p.addLine(to: CGPoint(x: 8.3, y: 3.4))
            }
            .stroke(colour, style: StrokeStyle(lineWidth: 1.35, lineCap: .round, lineJoin: .round))
            .frame(width: ArdiaFolder.chevronBox, height: ArdiaFolder.chevronBox)
            .rotationEffect(.degrees(open ? 0 : -90))
            .animation(ArdiaFolder.fold, value: open)
        }
    }

    /// A folder's heading: its folder where a tab's icon is, its name, the
    /// chevron after it, and a minus over the end with pages awake in it.
    struct Heading<Name: View>: View {
        @Environment(\.tabGlowBehind) private var behind
        @ObservedObject var prefs: Preferences
        let open: Bool
        /// Folded, with the page you are on drawn under it.
        let holdsShown: Bool
        /// A pin carried over it would go in.
        let target: Bool
        let mark: CGFloat
        var editing = false
        /// A live folder's own mark, in the folder's place.
        var live: String? = nil
        let hovering: Bool
        /// Put its pages down: none awake, none.
        let unload: (() -> Void)?
        /// A tab group's colour (ArdiaGroups.tint), else the space's.
        var tint: TabGlow.RGBA? = nil
        /// A tab group's x, where a pin folder has its minus.
        var close: (() -> Void)? = nil
        @ViewBuilder let name: (Color) -> Name

        var body: some View {
            let lit = TabGlow.lit(behind)
            let ink = ArdiaFolder.titleColour(dark: lit.sidebarDark, highContrast: prefs.highContrastText)
            HStack(spacing: 0) {
                if let live {
                    Image(systemName: live)
                        .font(.system(size: mark * 0.8))
                        .foregroundStyle(ink)
                        .frame(width: mark, height: mark)
                } else {
                    ArdiaFolder.Folder(target: open || target ? 1 : holdsShown ? ArdiaFolder.ajar : 0,
                                       palette: tint.map { ArdiaFolder.palette(tint: $0, dark: lit.sidebarDark,
                                                                               profileTint: lit.accent, backdrops: lit.tint) } ?? lit.folder,
                                       side: mark)
                }
                HStack(spacing: ArdiaFolder.chevronGap) {
                    name(ink).layoutPriority(-1)
                    if !editing {
                        // Ardia's half ink, raised until it reads at 3 : 1
                        // (savannah's).
                        ArdiaFolder.Chevron(open: open, colour: TabGlow.faint(lit.sidebarDark ? .white : .black,
                                                                              floor: 3, lit.tint).color)
                    }
                }
                .padding(.leading, ArdiaFolder.titleGap)
                Spacer(minLength: 4)
                if hovering, let unload {
                    ArdiaFolder.Unload(colour: ink, action: unload)
                } else if hovering, let close {
                    ArdiaFolder.Unload(colour: ink, symbol: "xmark", tip: "Close Group", action: close)
                }
            }
            .padding(.leading, ArdiaFolder.contentLeft)
            .padding(.trailing, ArdiaFolder.trailing)
            .background {
                // Ardia's `tab_pressed` where a carried pin would go in.
                if target {
                    RoundedRectangle(cornerRadius: ArdiaFolder.corner, style: .continuous)
                        .fill(TabGlow.lit(behind).hover.color)
                }
            }
        }
    }

    /// `close_control`'s Unload: a minus, where a tab's close is.
    struct Unload: View {
        let colour: Color
        var symbol = "minus"
        var tip = "Unload Tabs"
        let action: () -> Void
        @State private var over = false

        var body: some View {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(colour.opacity(over ? 0.9 : 0.6))
                    .frame(width: 20, height: 20)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(colour.opacity(over ? 0.1 : 0)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { over = $0 }
            .help(tip)
        }
    }

    // MARK: - the box round a folder (group_list.rs)

    /// sidebar layout: GROUP_INDENT, GROUP_INSET, GROUP_RADIUS (radius
    /// CARD), GROUP_BORDER; and the box's fade (HOVER_CARD_FADE_MS on
    /// HOVER_CARD).
    static let indent: CGFloat = 16
    static let inset: CGFloat = 3
    static let boxCorner: CGFloat = 12
    static let boxBorder: CGFloat = 0.5
    static let boxFade = Animation.timingCurve(0.25, 0.46, 0.45, 0.94, duration: 0.1)

    /// The dia tokens' `tab_group_neutral_background` and
    /// `tab_group_sidebar_stroke`, on the sidebar's ink.
    static func box(dark: Bool) -> (fill: Color, stroke: Color) {
        dark ? (Color(.sRGB, white: 1, opacity: 0.1), Color(.sRGB, white: 1, opacity: 0.1))
             : (Color(.sRGB, white: 0, opacity: 0.05), Color(.sRGB, white: 0, opacity: 0.1))
    }

    /// One drawn line of the pinned rows, as the box needs it.
    struct Line: Equatable {
        let folder: UUID?
        let depth: Int
        let step: CGFloat
    }

    /// The lines from FOLDER's heading at INDEX to the last it holds.
    static func span(of index: Int, in lines: [Line]) -> ClosedRange<Int> {
        var last = index
        while last + 1 < lines.count, lines[last + 1].depth > lines[index].depth { last += 1 }
        return index...last
    }

    /// The folder whose box the line at INDEX lights: a heading its own,
    /// else the nearest heading above it it sits in.
    static func folder(at index: Int, in lines: [Line]) -> Int? {
        guard lines.indices.contains(index) else { return nil }
        if lines[index].folder != nil { return index }
        var at = index - 1
        while at >= 0 {
            if lines[at].folder != nil, lines[at].depth < lines[index].depth { return at }
            at -= 1
        }
        return nil
    }

    /// The folder whose box the pointer at POINT is in: the innermost
    /// whose box, set in by its depth, it is inside.
    static func folder(under point: CGPoint, in lines: [Line]) -> UUID? {
        guard let line = line(atY: point.y, in: lines) else { return nil }
        var at = folder(at: line, in: lines)
        while let index = at, point.x < CGFloat(lines[index].depth) * indent {
            at = (0..<index).last { lines[$0].folder != nil && lines[$0].depth < lines[index].depth }
        }
        return at.flatMap { lines[$0].folder }
    }

    /// The line under Y, the lines stacked from 0 with their steps.
    static func line(atY y: CGFloat, in lines: [Line]) -> Int? {
        var top: CGFloat = 0
        for (i, line) in lines.enumerated() {
            if y >= top && y < top + line.step { return i }
            top += line.step
        }
        return nil
    }

    /// The pinned rows' lines, with the height each takes and the gap after.
    static func lines(_ rows: [PinRowLine], steps: [CGFloat]) -> [Line] {
        zip(rows, steps).map { row, step in
            switch row {
            case .folder(let folder, let depth): return Line(folder: folder.id, depth: depth, step: step)
            case .pin(_, let depth): return Line(folder: nil, depth: depth, step: step)
            case .item(_, _, let depth): return Line(folder: nil, depth: depth, step: step)
            }
        }
    }

    /// The pinned rows' boxes, lit by the pointer over them: Ardia's block
    /// takes its hover over its rows and the gaps between alike.
    struct Lighting: ViewModifier {
        let lines: [Line]
        let gap: CGFloat
        /// The folder a pin carried would go in.
        let target: UUID?
        let on: Bool
        @State private var over: CGPoint?

        func body(content: Content) -> some View {
            if on {
                let hovered = over.flatMap { ArdiaFolder.folder(under: $0, in: lines) }
                content
                    .background(alignment: .topLeading) { Boxes(lines: lines, gap: gap, lit: target ?? hovered) }
                    .onContinuousHover(coordinateSpace: .local) { phase in
                        switch phase {
                        case .active(let at): over = at
                        case .ended: over = nil
                        }
                    }
            } else {
                content
            }
        }
    }

    /// Every folder's box, the one lit (under the pointer, or where a pin
    /// would go in) shown, the others faded out.
    struct Boxes: View {
        @Environment(\.tabGlowBehind) private var behind
        let lines: [Line]
        let gap: CGFloat
        let lit: UUID?

        var body: some View {
            let colours = ArdiaFolder.box(dark: TabGlow.lit(behind).sidebarDark)
            let tops = lines.reduce(into: [CGFloat(0)]) { $0.append($0.last! + $1.step) }
            GeometryReader { geometry in
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    if let id = line.folder {
                        let span = ArdiaFolder.span(of: index, in: lines)
                        let top = tops[index]
                        let height = tops[span.upperBound + 1] - top - gap
                        let left = CGFloat(line.depth) * ArdiaFolder.indent
                        let shape = RoundedRectangle(cornerRadius: ArdiaFolder.boxCorner, style: .continuous)
                        shape.fill(colours.fill)
                            .overlay { shape.strokeBorder(colours.stroke, lineWidth: ArdiaFolder.boxBorder) }
                            .frame(width: max(0, geometry.size.width - left - CGFloat(line.depth) * ArdiaFolder.inset),
                                   height: height + 2 * ArdiaFolder.boxBorder)
                            .offset(x: left, y: top - ArdiaFolder.boxBorder)
                            .opacity(lit == id ? 1 : 0)
                            .animation(ArdiaFolder.boxFade, value: lit == id)
                    }
                }
            }
            .allowsHitTesting(false)
        }
    }
}

// [savannah] How Ardia's folders work (shown_tabs.rs, model.rs
// `kept_children`, group_list.rs `header`): a folded folder keeps in sight
// the page in front and every page you went to while it was folded, until
// a press on its heading puts those away (the page in front stays). Going
// to another tab no longer takes the page you were on out of the column.
extension Browser {
    /// The tab drawn even inside a folded folder or group: the one in front.
    var pinShowing: Tab.ID? { activeID }

    /// The pages kept in sight inside folded folders and groups, besides the
    /// one in front: Ardia's `shown_tab_ids`. A pinned page asleep is let go,
    /// as Ardia's is, unless it is in front.
    var foldShown: Set<Tab.ID> {
        guard TabGlow.on(prefs), !foldKept.isEmpty else { return [] }
        return Set(tabs.filter { foldKept.contains($0.id) && !($0.pin != nil && $0.asleep && $0.id != activeID) }.map(\.id))
    }

    /// The folders a pin is inside, its own first.
    private func pinFolderChain(_ tab: Tab) -> [UUID] {
        guard !tab.everywhere, var at = tab.pinFolder else { return [] }
        let folders = pinFolders
        var chain: [UUID] = []
        while !chain.contains(at), let folder = folders.first(where: { $0.id == at }) {
            chain.append(at)
            guard let parent = folder.parent else { break }
            at = parent
        }
        return chain
    }

    /// Hidden by a fold were it not kept: in a folded folder or group.
    private func inFold(_ tab: Tab) -> Bool {
        if tab.pin != nil {
            let folders = pinFolders
            return pinFolderChain(tab).contains { id in folders.first { $0.id == id }?.collapsed == true }
        }
        return tab.groupID.flatMap { id in tabGroups.first { $0.id == id } }?.collapsed == true
    }

    /// A tab come to the front (activeID): kept while its fold lasts.
    func keepInFold(_ id: Tab.ID?) {
        guard let id, TabGlow.on(prefs), !foldKept.contains(id),
              let tab = tabs.first(where: { $0.id == id }), inFold(tab) else { return }
        foldKept.insert(id)
    }

    /// A folder folded or opened: what it kept goes (Ardia's `toggled`),
    /// and folded over the page in front, that page is kept.
    func pinFolderToggled(_ id: UUID) {
        let ids = pinFolderSubtree(id)
        let inside = tabs.filter { $0.pin != nil && !$0.everywhere && $0.pinFolder.map(ids.contains) == true }.map(\.id)
        if !foldKept.isDisjoint(with: inside) { foldKept.subtract(inside) }
        keepInFold(activeID)
    }

    /// A group folded or opened, likewise.
    func tabGroupToggled(_ id: UUID?) {
        let inside = tabs.filter { tab in tab.groupID != nil && (id == nil || tab.groupID == id) }.map(\.id)
        if !foldKept.isDisjoint(with: inside) { foldKept.subtract(inside) }
        keepInFold(activeID)
    }

    /// Folded, with a page drawn under it: the folder's icon stands ajar.
    func pinFolderHoldsShown(_ folder: PinFolder) -> Bool {
        guard folder.collapsed else { return false }
        let ids = pinFolderSubtree(folder.id)
        let held = foldShown.union(pinShowing.map { [$0] } ?? [])
        return listedPins.contains { held.contains($0.id) && !$0.everywhere && $0.pinFolder.map(ids.contains) == true }
    }

    /// Folded, keeping pages besides the one in front (`shows_extra_tabs`).
    func pinFolderShowsExtra(_ folder: PinFolder) -> Bool {
        guard folder.collapsed else { return false }
        let ids = pinFolderSubtree(folder.id)
        let kept = foldShown.subtracting(activeID.map { [$0] } ?? [])
        return listedPins.contains { kept.contains($0.id) && !$0.everywhere && $0.pinFolder.map(ids.contains) == true }
    }

    /// The pins in it, and in the folders in it, with a page up.
    func pinFolderAwake(_ folder: PinFolder) -> [Tab] {
        let ids = pinFolderSubtree(folder.id)
        return listedPins.filter { !$0.everywhere && $0.pinFolder.map(ids.contains) == true && $0.built != nil }
    }

    /// A press on a folder's heading, as Ardia's: folded and keeping pages
    /// besides the one in front, those go; otherwise it opens or folds.
    func pressPinFolder(_ folder: PinFolder) {
        if TabGlow.on(prefs), pinFolderShowsExtra(folder) {
            let ids = pinFolderSubtree(folder.id)
            foldKept.subtract(tabs.filter { $0.pin != nil && $0.pinFolder.map(ids.contains) == true }.map(\.id))
            return
        }
        togglePinFolder(folder.id)
    }

    /// Ardia's minus (group_unload.rs `unload_group`, pinned: shown when
    /// folded): the pages behind put to sleep; with none behind, folded,
    /// the page on screen put down; an open folder folded.
    func unloadPinFolder(_ folder: PinFolder) {
        let awake = pinFolderAwake(folder)
        var onScreen: Set<Tab.ID> = []
        if let activeID {
            onScreen.insert(activeID)
            if let pair = splits.first(where: { $0.contains(activeID) }) { onScreen.formUnion(pair.tabs) }
        }
        let front = awake.filter { onScreen.contains($0.id) }
        let behind = awake.filter { !onScreen.contains($0.id) }
        if !front.isEmpty && behind.isEmpty && folder.collapsed {
            front.forEach { close($0) }
        } else if !behind.isEmpty {
            behind.forEach { sleep($0, byHand: true) }
        }
        if !folder.collapsed { setPinFolderFolded(folder.id, true) }
    }
}
