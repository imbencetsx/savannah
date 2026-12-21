import AppKit
import CoreText
import SwiftUI

// [savannah] The welcome's headings, and the app's other large ones (a
// Settings section's, a panel's, About's), in Instrument Serif, inflated: drawn
// from the font's own outlines with a round-joined stroke in the same
// colour under the fill, which fattens and rounds the letters, and set a
// little tight. Instrument Serif (SIL Open Font License, Fonts/OFL.txt) is
// carried in the app's Resources/Fonts; without it (a bare `swift run`),
// New York's serif stands in.
enum WelcomeSerif {
    static let fontName = "InstrumentSerif-Regular"
    /// The stroke across, a share of the size: half of it shows round each
    /// letter, the other half is under the fill.
    static let inflate: CGFloat = 0.059
    /// Between letters, a share of the size.
    static let tracking: CGFloat = -0.049
    /// The same for the app's own headings, smaller than the welcome's:
    /// as tight, their words ran together.
    static let looser: CGFloat = -0.006

    /// The size of the welcome's title, and of each page's heading.
    static let titleSize: CGFloat = 60
    static let headingSize: CGFloat = 38

    /// Coming in, a heading puffs up: from the plain serif, a little
    /// smaller, the letters swell past their weight and settle back.
    static let puff = Animation.spring(response: 0.62, dampingFraction: 0.52)
    /// The size it starts at, a share of its own.
    static let puffFrom: CGFloat = 0.84

    private static var registered = false

    /// Instrument Serif made known to the app, once.
    static func register() {
        guard !registered else { return }
        registered = true
        guard let url = Bundle.main.url(forResource: "InstrumentSerif-Regular", withExtension: "ttf", subdirectory: "Fonts") else { return }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }

    static func font(_ size: CGFloat) -> CTFont {
        register()
        let font = CTFontCreateWithName(fontName as CFString, size, nil)
        if (CTFontCopyPostScriptName(font) as String) == fontName { return font }
        let system = NSFont.systemFont(ofSize: size)
        let serif = system.fontDescriptor.withDesign(.serif).flatMap { NSFont(descriptor: $0, size: size) } ?? system
        return serif as CTFont
    }

    /// A line set: each letter's outline, placed, and the whole line's box.
    /// The box leaves room for the stroke all round.
    struct Line {
        var glyphs: [Path]
        var size: CGSize
        var path: Path { glyphs.reduce(into: Path()) { $0.addPath($1) } }
    }

    static func line(_ text: String, size: CGFloat, tracking: CGFloat = tracking) -> Line {
        let font = font(size)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTKernAttributeName as String): tracking * size,
        ]
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading)) - tracking * size
        let pad = ceil(inflate * size / 2) + 1
        var glyphs: [Path] = []
        for run in CTLineGetGlyphRuns(line) as? [CTRun] ?? [] {
            let count = CTRunGetGlyphCount(run)
            var ids = [CGGlyph](repeating: 0, count: count)
            var points = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &ids)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &points)
            let runAttributes = CTRunGetAttributes(run) as NSDictionary
            let runFont = runAttributes[kCTFontAttributeName as String].map { $0 as! CTFont } ?? font
            for (glyph, point) in zip(ids, points) {
                var place = CGAffineTransform(translationX: pad + point.x, y: pad + ascent - point.y).scaledBy(x: 1, y: -1)
                guard let outline = CTFontCreatePathForGlyph(runFont, glyph, &place) else { continue }
                glyphs.append(Path(outline))
            }
        }
        return Line(glyphs: glyphs, size: CGSize(width: ceil(width + pad * 2), height: ceil(ascent + descent + pad * 2)))
    }
}

/// One outline, as drawn.
private struct Outline: Shape {
    let path: Path
    func path(in rect: CGRect) -> Path { path }
}

/// An outline inflated: the round stroke under the fill. `puff` is how far:
/// none is the plain serif, one its full weight, past one swollen (a
/// spring going over on its way in).
struct InflatedOutline: View, Animatable {
    let path: Path
    let size: CGFloat
    var puff: CGFloat = 1

    var animatableData: CGFloat {
        get { puff }
        set { puff = newValue }
    }

    var body: some View {
        ZStack {
            Outline(path: path)
                .stroke(style: StrokeStyle(lineWidth: max(0, WelcomeSerif.inflate * size * puff), lineCap: .round, lineJoin: .round))
            Outline(path: path).fill()
        }
        // Stroke and fill as one, so a letter fading shows no outline.
        .compositingGroup()
    }
}

/// A welcome heading in the inflated serif, puffing up as it comes in.
struct SerifHeading: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let text: String
    var size: CGFloat = WelcomeSerif.headingSize
    /// Where it grows from: a heading from its start, the title, centred,
    /// from its middle.
    var from: UnitPoint = .leading
    var tracking: CGFloat = WelcomeSerif.tracking
    @State private var puffed = false

    var body: some View {
        let line = WelcomeSerif.line(text, size: size, tracking: tracking)
        InflatedOutline(path: line.path, size: size, puff: puffed ? 1 : 0)
            .foregroundStyle(Palette.ink)
            .frame(width: line.size.width, height: line.size.height, alignment: .topLeading)
            .scaleEffect(puffed ? 1 : WelcomeSerif.puffFrom, anchor: from)
            .animation(reduceMotion ? nil : WelcomeSerif.puff.delay(0.08), value: puffed)
            .onAppear { puffed = true }
            // The stroke's room at the start, so the letters line up with
            // the text under them.
            .padding(.leading, -(ceil(WelcomeSerif.inflate * size / 2) + 1))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(text)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A large heading in the app: the inflated serif where the line has the
/// room, else the Mac's own type, which can be cut short.
struct SerifTitle: View {
    let text: String
    var size: CGFloat = 32
    var from: UnitPoint = .leading

    var body: some View {
        ViewThatFits(in: .horizontal) {
            SerifHeading(text: text, size: size, from: from, tracking: WelcomeSerif.looser)
            Text(text)
                .font(.system(size: size * 0.6, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
        }
    }
}
