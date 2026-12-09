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

    /// How much of the colour the glass takes: enough to be seen as the
    /// space's, little enough that the words on it stay in ink.
    static func strength(dark: Bool) -> Double { dark ? 0.42 : 0.3 }

    func body(content: Content) -> some View {
        let tinted = tint?.opacity(Self.strength(dark: scheme == .dark))
        if #available(macOS 26, *) {
            content
                .glassEffect(tinted.map { SwiftUI.Glass.regular.tint($0) } ?? SwiftUI.Glass.regular, in: shape)
                .shadow(color: .black.opacity(0.12), radius: 16, y: 5)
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
