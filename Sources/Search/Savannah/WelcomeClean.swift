import AppKit
import SwiftUI

// The welcome, savannah's way: Search's pages (Welcome.swift), cleaner. Each
// stands on one pane of the Mac's Liquid Glass; the first says what this is
// in a line; the third makes the window yours, each choice a picture of it
// (LookShowcase) and its colour, which the stage behind turns to
// (WelcomeStage); and the fourth's long list of shortcuts is folded under
// one line.
//
// Search's WelcomePanel hooks in from four tagged lines.

/// A welcome page on one pane of the Mac's Liquid Glass; on the wash before
/// macOS 26.
struct WelcomeCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme

    @ViewBuilder func body(content: Content) -> some View {
        if WelcomeStyle.plain {
            content // Search's: the page on its plain ground
        } else {
            pane(content)
        }
    }

    private func pane(_ content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return content
            .padding(.horizontal, 36)
            .padding(.vertical, 32)
            .background {
                if scheme == .dark { shape.fill(.black.opacity(0.38)) }
            }
            .realGlass(in: shape, otherwise: Palette.wash)
    }
}

/// Welcome text sits over moving colours rather than the browser's grey ground.
enum WelcomeContrast {
    /// On the plain ground, Search's own greys.
    static var detail: Color { WelcomeStyle.plain ? Palette.muted : ink(light: 0.29, dark: 0.92) }
    static var quiet: Color { WelcomeStyle.plain ? Palette.faint : ink(light: 0.34, dark: 0.87) }

    private static func ink(light: CGFloat, dark: CGFloat) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(white: isDark ? dark : light, alpha: 1)
        })
    }
}

@MainActor
enum WelcomeClean {
    /// The page the welcome opens at: the first, unless the bench asks for
    /// another to picture it (SavannahBench `welcomepage`, test runs only).
    static var startPage = 0

    /// The first page's line: what this is, in a breath.
    static let line = "A quiet browser, on glass. Fast, light, and yours to shape: pick a look, bring your things over, and start."
}

/// The third page: the window made yours. Its look, each a picture of the
/// window; light, dark or the Mac's own, each that look in it; and where the
/// tabs go, for the look that leaves that open.
struct WelcomeLooks: View {
    @ObservedObject var prefs: Preferences
    /// The window the welcome is in: its first space takes the colour
    /// picked here (WelcomeColour).
    @ObservedObject var browser: Browser

    var body: some View {
        let look = WindowLook.current(prefs)
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Make it yours.")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                Text("Pick how the window looks. All of it can be changed any time in Settings › Appearance.")
                    .font(.system(size: 13.5))
                    .foregroundStyle(WelcomeContrast.detail)
                    .fixedSize(horizontal: false, vertical: true)
            }
            LookChoices(prefs: prefs)
                .environment(\.glassCards, true)
            VStack(alignment: .leading, spacing: 8) {
                label("Colour")
                WelcomeColour(browser: browser)
            }
            HStack(alignment: .top, spacing: 28) {
                VStack(alignment: .leading, spacing: 8) {
                    label("Light or dark")
                    Pictures(options: Look.allCases.map { shade in
                        (shade, shade == .system ? "Auto" : shade.title, AnyView(shaded(look, shade)))
                    }, selection: $prefs.look)
                }
                if look == .plain {
                    VStack(alignment: .leading, spacing: 8) {
                        label("Tabs")
                        Segmented(options: [(true, "Down the side"), (false, "Across the top")],
                                  selection: Binding(get: { prefs.sidebar },
                                                     set: { on in withAnimation(Motion.glide) { prefs.sidebar = on } }))
                    }
                    .transition(.opacity)
                }
            }
        }
        .animation(Motion.glide, value: look)
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .medium))
            .foregroundStyle(WelcomeContrast.quiet)
            .textCase(.uppercase)
            .tracking(0.6)
    }

    /// The look chosen, in light, in dark, or half and half for Auto.
    @ViewBuilder private func shaded(_ look: WindowLook, _ shade: Look) -> some View {
        switch shade {
        case .light: WindowLookPicture(look: look).environment(\.colorScheme, .light)
        case .dark: WindowLookPicture(look: look).environment(\.colorScheme, .dark)
        case .system:
            GeometryReader { box in
                ZStack {
                    WindowLookPicture(look: look).environment(\.colorScheme, .light)
                    WindowLookPicture(look: look).environment(\.colorScheme, .dark)
                        .mask(alignment: .trailing) { Rectangle().frame(width: box.size.width / 2) }
                }
            }
        }
    }
}

/// The shortcuts worth knowing, folded under one line until it is clicked.
struct WelcomeMore<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(Motion.glide) { open.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .rotationEffect(.degrees(open ? 90 : 0))
                    Text("Shortcuts worth knowing")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .foregroundStyle(WelcomeContrast.detail)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                ScrollView {
                    content()
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 260)
                .transition(.opacity)
            }
        }
    }
}
