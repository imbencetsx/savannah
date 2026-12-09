import SwiftUI

// [savannah] Every line that pops up to say something, ⇧⌘C's toast, the
// line at the bottom, the small window's and the hiding mode's hint, on the
// Mac's own Liquid Glass, tinted the space's colour, as the address bar's
// glow is: plain glass in a space with none. Before macOS 26, a thin
// material with the same tint. Hooked in App.swift, Sharing.swift and
// Little.swift where Search drew them on its white ground.

struct ToastGlass<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    /// The space's colour, or nil for plain glass.
    let tint: Color?
    let shape: S

    /// How much of the colour the glass takes: a breath, so it is the
    /// glass that is seen, bending what is behind it, and only then the
    /// space's colour in it.
    static func strength(dark: Bool) -> Double { dark ? 0.2 : 0.14 }

    func body(content: Content) -> some View {
        let tinted = tint?.opacity(Self.strength(dark: scheme == .dark))
        if #available(macOS 26, *) {
            // The glass alone: its own edge and depth, no shadow painted on.
            content
                .glassEffect((tinted.map { SwiftUI.Glass.regular.tint($0) } ?? SwiftUI.Glass.regular).interactive(), in: shape)
        } else {
            content
                .background { shape.fill(tinted ?? .clear) }
                .background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(scheme == .dark ? 0.14 : 0.5), lineWidth: 0.75))
                .shadow(color: .black.opacity(0.12), radius: 16, y: 5)
        }
    }
}

/// The popups' shape: rounded corners, not a capsule's half circles.
enum ToastShape {
    static let corner: CGFloat = 12
    static var shape: RoundedRectangle { RoundedRectangle(cornerRadius: corner, style: .continuous) }
}

enum ToastTint {
    /// The colour a window's lines are tinted: its space's first, or none.
    @MainActor static func colour(for browser: Browser) -> Color? {
        AddressGlow.colours(for: browser).first
    }
}

extension View {
    /// On tinted Liquid Glass, as every savannah line is (ToastGlass).
    func toastGlass<S: InsettableShape>(_ tint: Color?, in shape: S) -> some View {
        modifier(ToastGlass(tint: tint, shape: shape))
    }
}

/// A pane of the Mac's own Liquid Glass, not a fill dressed as one: SwiftUI's
/// `glassEffect`, tinted when asked, answering the pointer when interactive.
/// Before macOS 26, `otherwise`, the flat ground it stood on.
struct RealGlass<S: Shape>: ViewModifier {
    let shape: S
    var tint: Color? = nil
    var interactive = false
    var otherwise: Color = .clear
    @Environment(\.plainGlass) private var plain

    func body(content: Content) -> some View {
        if #available(macOS 26, *), !plain {
            let glass = tint.map { SwiftUI.Glass.regular.tint($0) } ?? SwiftUI.Glass.regular
            content.glassEffect(interactive ? glass.interactive() : glass, in: shape)
        } else {
            content.background(otherwise, in: shape)
        }
    }
}

extension View {
    /// On real Liquid Glass (RealGlass).
    func realGlass<S: Shape>(in shape: S, tint: Color? = nil, interactive: Bool = false, otherwise: Color = .clear) -> some View {
        modifier(RealGlass(shape: shape, tint: tint, interactive: interactive, otherwise: otherwise))
    }
}

extension EnvironmentValues {
    /// Whether the look cards stand on panes of glass, as on the welcome.
    @Entry var glassCards = false
    /// Whether glass is left as the flat ground it would stand on (the
    /// welcome, in its plain monochrome look: WelcomeStyle).
    @Entry var plainGlass = false
}
