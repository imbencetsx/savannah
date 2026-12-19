import AppKit
import SwiftUI

// [savannah] The glass every popup stands on, the copy toast, the lines and
// cards over the page, the ⌘T field and its list: the window's own glass in
// small. A thick blur of what is under it, a smoke (frost in light mode)
// the window's ground is made of, and the space's colour in it as much as
// the window's glass wears it (its Transparency, `popupAmount`), held back
// so a popup never shouts over the page. A hairline and a soft shadow set
// it off the page.

struct PaneGlass<S: Shape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.popupTint) private var tint
    @Environment(\.popupAmount) private var amount
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.popupLiquid) private var liquid
    let shape: S
    var shadow = true
    var tintEmphasis: Double = 1

    /// The smoke under the colour: the window's dark ground, most of it.
    static var smoke: Color { Color(white: 0.08) }
    static var smokeAmount: Double { 0.58 }
    static var frostAmount: Double { 0.62 }
    /// The most of the space's colour a popup carries, at Transparency's
    /// least: a hint of the window's colour, not a coat of it.
    static var mostColourDark: Double { 0.3 }
    static var mostColourLight: Double { 0.16 }

    /// How much of the space's colour lies on a popup.
    static func colour(amount: Double, dark: Bool) -> Double {
        min(max(amount, 0), 1) * (dark ? mostColourDark : mostColourLight)
    }

    /// Liquid Glass's tint: the smoke (or frost) with the space's colour
    /// mixed in, as thick as the frosted pane's.
    static func liquidTint(_ tint: Color?, amount: Double, dark: Bool) -> Color {
        let base = (dark ? NSColor(white: 0.08, alpha: 1) : NSColor.white).usingColorSpace(.sRGB) ?? .black
        var mixed = base
        if let tint, let rgb = NSColor(tint).usingColorSpace(.sRGB),
           let blend = base.blended(withFraction: colour(amount: amount, dark: dark) * 1.3, of: rgb) {
            mixed = blend
        }
        return Color(nsColor: mixed.withAlphaComponent(dark ? 0.62 : 0.6))
    }

    func body(content: Content) -> some View {
        let dark = scheme == .dark
        if #available(macOS 26, *), liquid, !solid {
            // The window is Liquid Glass: so are its popups, in its smoke
            // and colour.
            content
                .glassEffect(SwiftUI.Glass.regular.tint(Self.liquidTint(tint, amount: min(1, amount * tintEmphasis), dark: dark)), in: shape)
                .shadow(color: .black.opacity(shadow ? (dark ? 0.28 : 0.1) : 0), radius: 22, y: 8)
        } else {
            frosted(content, dark: dark)
        }
    }

    private func frosted(_ content: Content, dark: Bool) -> some View {
        content
            .background {
                ZStack {
                    if solid {
                        shape.fill(dark ? Self.smoke : Color.white)
                    } else {
                        shape.fill(dark ? .ultraThinMaterial : .thinMaterial)
                        shape.fill(dark ? Self.smoke.opacity(Self.smokeAmount) : Color.white.opacity(Self.frostAmount))
                    }
                    if let tint {
                        shape.fill(tint.opacity(Self.colour(amount: amount * tintEmphasis, dark: dark)))
                    }
                }
                .allowsHitTesting(false)
            }
            .overlay {
                shape.stroke(dark ? Color.white.opacity(0.1) : Color.black.opacity(0.08), lineWidth: 0.5)
                    .allowsHitTesting(false)
            }
            .shadow(color: .black.opacity(shadow ? (dark ? 0.34 : 0.12) : 0), radius: 22, y: 8)
    }
}

/// The picked row of a list on the pane: a light veil, with a breath of
/// the space's colour.
struct PanePick: View {
    @Environment(\.popupTint) private var tint
    @Environment(\.popupAmount) private var amount
    var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        ZStack {
            shape.fill(Color.white.opacity(hovering ? 0.06 : 0.1))
            if let tint, !hovering { shape.fill(tint.opacity(0.1 + 0.12 * min(max(amount, 0), 1))) }
        }
    }
}

extension View {
    /// On the popups' glass (PaneGlass).
    func paneGlass<S: Shape>(in shape: S, shadow: Bool = true, tintEmphasis: Double = 1) -> some View {
        modifier(PaneGlass(shape: shape, shadow: shadow, tintEmphasis: tintEmphasis))
    }
}

extension EnvironmentValues {
    /// How much of the space's colour the window's glass wears (its
    /// Transparency, ExactColour.tint), for its popups to wear in kind.
    @Entry var popupAmount: Double = 1
    /// Whether the window is Liquid Glass, and its popups with it.
    @Entry var popupLiquid = false
}

extension ExactColour {
    /// How much of the space's colour this window's popups carry: as the
    /// window's glass does, or all of it with no glass.
    @MainActor static func popupAmount(_ browser: Browser) -> Double {
        guard browser.prefs.glass else { return 1 }
        return tint(clear: SpaceGlass.shared.clear(browser.washSpace.id, browser.prefs))
    }
}
