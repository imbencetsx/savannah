import SwiftUI

// [savannah] Every line that pops up to say something, ⇧⌘C's toast, the
// line at the bottom, the small window's and the hiding mode's hint, on the
// Mac's own Liquid Glass: dark smoke in dark mode, as the floating field's
// is (DarkGlass), white frost in light mode, with the space's colour in it.
// Before macOS 26, a thin material with the same tint. Hooked in
// App.swift, Sharing.swift and Little.swift where Search drew them on its
// white ground.

struct ToastGlass<S: InsettableShape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    /// The space's colour, or nil for plain glass.
    let tint: Color?
    let shape: S

    func body(content: Content) -> some View {
        // The floating field's look: dark, its smoke (DarkGlass); light,
        // white frost with a soft shadow. The space's colour in either.
        let dark = scheme == .dark
        let glass = DarkGlass.tint(with: tint, dark: dark)
        lit(content, glass: glass, dark: dark).modifier(PopIn())
    }

    @ViewBuilder
    private func lit(_ content: Content, glass: Color, dark: Bool) -> some View {
        if #available(macOS 26, *) {
            // The floating field's glass exactly (FieldGlass): its tint,
            // nothing laid over it, the window's light or dark.
            content
                .glassEffect(SwiftUI.Glass.regular.tint(glass).interactive(), in: shape)
                .shadow(color: .black.opacity(dark ? 0 : 0.12), radius: 18, y: 6)
        } else {
            content
                .background { shape.fill(glass) }
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(dark ? 0.12 : 0.6), lineWidth: 0.5))
                .shadow(color: .black.opacity(dark ? 0.2 : 0.12), radius: 16, y: 5)
        }
    }
}

/// How a popup comes in: at once, and with a little weight to it, as a
/// thing set down on the page, not faded up over it. It springs from a
/// touch smaller to its size, past it a hair and back, while its glass
/// clears in a tenth of a second. With Reduce Motion, it is simply there.
struct PopIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Ticks each time the popup is asked for again while it is up
    /// (PopAgain): it pops once more where it stands, not a second one.
    @Environment(\.popAgain) private var again
    @State private var shown = false
    /// Snapped small for a replay, then sprung back to its size.
    @State private var squeezed = false

    /// The size it springs from.
    static let from: CGFloat = 0.9
    /// Quick, and a little under-damped, so it settles with a give.
    static var spring: Animation { .spring(response: 0.24, dampingFraction: 0.64) }
    /// How long its glass takes to clear.
    static let fade: Double = 0.1

    private var still: Bool { reduceMotion || Motion.reduced }

    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || still ? 1 : Self.from)
            .animation(still ? nil : Self.spring, value: shown)
            .scaleEffect(squeezed ? Self.from : 1)
            .opacity(shown || still ? 1 : 0)
            .animation(still ? nil : .easeOut(duration: Self.fade), value: shown)
            .onAppear { shown = true }
            .onChange(of: again) { _, _ in replay() }
    }

    /// Pressed again: snaps a touch smaller at once, and springs back, as
    /// it came in; however fast the keys come, it is one popup.
    private func replay() {
        guard !still, shown else { return }
        var snap = Transaction()
        snap.disablesAnimations = true
        withTransaction(snap) { squeezed = true }
        DispatchQueue.main.async {
            withAnimation(Self.spring) { squeezed = false }
        }
    }
}

/// How many times each window's popups have been asked for: a toast's
/// words put up again (⇧⌘C pressed over and over), so the one up replays
/// its pop rather than a second coming. ⌘F counts its own (findFocus).
@MainActor final class PopAgain: ObservableObject {
    static let shared = PopAgain()
    @Published private(set) var announced: [ObjectIdentifier: Int] = [:]

    /// A line or toast put up in this window, again or the first time.
    static func announce(in browser: Browser) {
        shared.announced[ObjectIdentifier(browser), default: 0] += 1
    }

    func announced(in browser: Browser) -> Int {
        announced[ObjectIdentifier(browser)] ?? 0
    }
}

/// Hands a window's announcement count down to its toast and line, which
/// replay their pop on it (PopIn).
struct AnnouncedAgain: ViewModifier {
    @ObservedObject private var again = PopAgain.shared
    let browser: Browser

    func body(content: Content) -> some View {
        content.environment(\.popAgain, again.announced(in: browser))
    }
}

extension View {
    /// Replays the popup's pop each time this window puts up words again.
    func announcedAgain(in browser: Browser) -> some View {
        modifier(AnnouncedAgain(browser: browser))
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

/// Every other popup, Search's cards that floated on its white ground with
/// a hairline and a shadow (the site's questions, ⌘F, the offers, the
/// status line, the panels), on the copy toast's glass: the same Liquid
/// Glass, tinted the window's space colour (`popupTint`, set where the
/// window is drawn), plain glass where there is none.
struct PopupGlass<S: InsettableShape>: ViewModifier {
    @Environment(\.popupTint) private var tint
    let shape: S

    func body(content: Content) -> some View {
        content.toastGlass(tint, in: shape)
    }
}

/// A popover's ground from macOS 26: the popover's own Liquid Glass, not
/// Search's white over it, with the space's colour in it as the copy
/// toast has.
struct PopoverGlass: ViewModifier {
    @Environment(\.popupTint) private var tint
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.background(DarkGlass.tint(with: tint, dark: scheme == .dark))
    }
}

extension View {
    /// On the copy toast's tinted Liquid Glass (PopupGlass).
    func popupGlass<S: InsettableShape>(in shape: S) -> some View {
        modifier(PopupGlass(shape: shape))
    }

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
    /// The colour a window's popups are tinted: its space's, or none for
    /// plain glass (PopupGlass).
    @Entry var popupTint: Color? = nil
    /// Ticks when the popup is asked for again while up (PopIn replays).
    @Entry var popAgain = 0
}
