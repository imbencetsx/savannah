import AppKit
import SwiftUI

// A space's colour exactly as picked: not toned to a strength, not held to
// the wash's band, not let down onto a backing. Whatever the strength,
// light or dark, glass or not, the sidebar is the colour in the picker.

extension SpaceGradient {
    /// The colours as picked, with no band of lightness or chroma.
    var exact: [OKLab] {
        Array(colours.compactMap(OKLab.init(hex:)).prefix(Self.most))
    }

    /// Stops through the colours as picked: one colour twice is that colour.
    func exactStops(count: Int = 24) -> [Gradient.Stop] {
        let lab = exact
        guard lab.count >= 2 else { return [] }
        return (0..<count).map { step in
            let t = Double(step) / Double(count - 1)
            let (r, g, b) = OKLab.along(lab, at: t).srgb
            return Gradient.Stop(color: Color(.sRGB, red: r, green: g, blue: b), location: t)
        }
    }

    /// The middle of the colours as picked, for which ink reads on it.
    var exactMiddle: OKLab? {
        let lab = exact
        guard lab.count >= 2 else { return lab.first }
        return OKLab.along(lab, at: 0.5)
    }
}

enum ExactColour {
    /// Below this OKLab lightness white ink reads better than black.
    static let darkBelow = 0.62

    /// How much of the colour lies on the glass: Transparency's own, the
    /// colour solid at nought and still plain to see at one.
    static func tint(clear: Double) -> Double { 1 - (1 - leastTint) * min(max(clear, 0), 1) }

    /// The colour at Transparency one: the glass mostly clear, the colour
    /// still there.
    static let leastTint = 0.3

    /// From this much colour on the glass the ink goes by the colour.
    static let inkFrom = 0.6

    /// A look's colour, as picked: what the ink goes by.
    static func lab(of look: SpaceLook?) -> OKLab? {
        switch look {
        case .gradient(let gradient)?: return gradient.exactMiddle
        case .colour(let colour)? where Spaces.colours.indices.contains(colour) && colour > 0:
            guard let c = NSColor(Spaces.colours[colour]).usingColorSpace(.sRGB) else { return nil }
            return OKLab(r: c.redComponent, g: c.greenComponent, b: c.blueComponent)
        default: return nil
        }
    }

    /// The scheme ink must take on the look's colour, or nil with no colour.
    static func scheme(for look: SpaceLook?) -> ColorScheme? {
        lab(of: look).map { $0.L < darkBelow ? .dark : .light }
    }
}

/// Ink that reads on the colour as picked: light on a deep colour, dark on
/// a pale one, whatever the Mac's own appearance.
struct ExactInk: ViewModifier {
    let look: SpaceLook?
    /// The colour is most of what lies under the ink.
    var solid = true

    func body(content: Content) -> some View {
        if solid, let scheme = ExactColour.scheme(for: look) {
            content.environment(\.colorScheme, scheme)
        } else {
            content
        }
    }
}
