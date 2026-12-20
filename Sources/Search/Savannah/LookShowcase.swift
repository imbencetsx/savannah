import SwiftUI

// The look, shown (Settings › Appearance, savannah): the window's three
// looks side by side, each a small picture of the window drawn as it would
// be, so one is chosen by seeing it rather than by reading about it. A click
// on one turns it on, as its own switch further down does.
//
// Settings' appearance page draws it at its top from one tagged line.

enum WindowLook: String, CaseIterable, Identifiable {
    case plain, arc, clean
    var id: String { rawValue }

    var title: String {
        switch self {
        case .plain: return "Classic"
        case .arc: return "Card"
        case .clean: return "Roomy"
        }
    }

    var detail: String {
        switch self {
        case .plain: return "As it comes"
        case .arc: return "Raised tab, colour, a soft card"
        case .clean: return "Room to breathe, glass, a dashed line"
        }
    }

    /// The look the window wears now.
    @MainActor static func current(_ prefs: Preferences) -> WindowLook {
        prefs.cleanLook ? .clean : prefs.arcMode ? .arc : .plain
    }

    /// Puts this look on, taking the other off.
    @MainActor func choose(_ prefs: Preferences) {
        switch self {
        case .plain:
            prefs.setCleanLook(false)
            prefs.setArcMode(false)
        case .arc:
            prefs.setCleanLook(false)
            prefs.setArcMode(true)
        case .clean:
            // Both on (each has its own switch): Arc mode going puts back
            // the layout it found, maybe tabs across the top, so the Clean
            // look goes off and on again to lay its column out once more.
            let both = prefs.cleanLook && prefs.arcMode
            prefs.setArcMode(false)
            if both { prefs.setCleanLook(false) }
            prefs.setCleanLook(true)
        }
    }
}

/// The three looks, each a picture of the window, the one on now ringed.
struct LookShowcase: View {
    @ObservedObject var prefs: Preferences

    var body: some View {
        GroupBlock(title: "Look", icon: "paintpalette") {
            LookChoices(prefs: prefs)
        }
    }
}

/// The three looks side by side, for Settings and the welcome.
struct LookChoices: View {
    @ObservedObject var prefs: Preferences

    var body: some View {
        HStack(spacing: 12) {
            ForEach(WindowLook.allCases) { look in
                LookCard(look: look, chosen: WindowLook.current(prefs) == look) {
                    withAnimation(Motion.glide) { look.choose(prefs) }
                }
            }
        }
    }
}

private struct LookCard: View {
    let look: WindowLook
    let chosen: Bool
    let act: () -> Void
    @State private var hovering = false
    /// On the welcome, each card is a pane of real glass.
    @Environment(\.glassCards) private var glassCards

    var body: some View {
        Button(action: act) {
            VStack(alignment: .leading, spacing: 8) {
                WindowLookPicture(look: look)
                    .aspectRatio(1.55, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .strokeBorder(chosen ? Color.accentColor : Palette.hairline, lineWidth: chosen ? 2.5 : 1)
                    )
                    .scaleEffect(hovering && !chosen ? 1.02 : 1)
                HStack(spacing: 6) {
                    Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 12))
                        .foregroundStyle(chosen ? Color.accentColor : (glassCards ? WelcomeContrast.quiet : Palette.muted))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(look.title)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Palette.ink)
                        Text(look.detail)
                            .font(.system(size: 10.5))
                            .foregroundStyle(glassCards ? WelcomeContrast.detail : Palette.muted)
                    }
                }
            }
            .padding(glassCards ? 8 : 0)
            .modifier(CardGlass(on: glassCards, chosen: chosen))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
        .onHover { hovering = $0 }
        .animation(Motion.quick, value: hovering)
        .animation(Motion.quick, value: chosen)
        .accessibilityLabel(look.title)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A small window in one look: its column with the lights, the address, the
/// pinned tiles and a few tabs, and the page beside it.
struct WindowLookPicture: View {
    let look: WindowLook
    @Environment(\.colorScheme) private var scheme

    private var dark: Bool { scheme == .dark }
    private var ink: Color { dark ? .white : .black }

    var body: some View {
        GeometryReader { box in
            let w = box.size.width, h = box.size.height
            let column = w * (look == .clean ? 0.36 : 0.33)
            let unit = h / 100
            ZStack(alignment: .topLeading) {
                ground
                // The page, on a card.
                RoundedRectangle(cornerRadius: unit * (look == .plain ? 3 : 5), style: .continuous)
                    .fill(dark ? Color(white: 0.16) : .white)
                    .shadow(color: .black.opacity(look == .arc ? 0.18 : 0), radius: unit * 2, y: unit * 0.5)
                    .overlay(alignment: .topLeading) { pageLines(unit) }
                    .frame(width: w - column - unit * 4, height: h - unit * 8)
                    .offset(x: column, y: unit * 4)
                columnPicture(width: column, unit: unit)
            }
        }
    }

    @ViewBuilder private var ground: some View {
        switch look {
        case .arc:
            LinearGradient(colors: dark ? [Color(red: 0.32, green: 0.2, blue: 0.45), Color(red: 0.15, green: 0.22, blue: 0.42)]
                                        : [Color(red: 0.85, green: 0.78, blue: 0.98), Color(red: 0.72, green: 0.84, blue: 0.98)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        case .clean:
            dark ? Color(white: 0.17) : Color(white: 0.9)
        case .plain:
            dark ? Color(white: 0.13) : Color(white: 0.94)
        }
    }

    private func pageLines(_ unit: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: unit * 4) {
            RoundedRectangle(cornerRadius: unit).fill(ink.opacity(0.14)).frame(width: unit * 34, height: unit * 6)
            ForEach(0..<4, id: \.self) { line in
                RoundedRectangle(cornerRadius: unit).fill(ink.opacity(0.07))
                    .frame(width: unit * CGFloat([58, 50, 62, 40][line]), height: unit * 3.5)
            }
        }
        .padding(unit * 8)
    }

    private func columnPicture(width: CGFloat, unit: CGFloat) -> some View {
        let inset = unit * (look == .clean ? 4 : 3)
        let inner = width - inset * 2
        return VStack(alignment: .leading, spacing: unit * (look == .clean ? 3.5 : 2.5)) {
            // The lights, and what sits beside them.
            HStack(spacing: unit * 2) {
                ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.79, blue: 0.25)],
                        id: \.self) { colour in
                    Circle().fill(colour).frame(width: unit * 4.5, height: unit * 4.5)
                }
                Spacer(minLength: 0)
                topSymbols(unit)
            }
            .frame(height: unit * (look == .clean ? 9 : 7))
            // The address.
            RoundedRectangle(cornerRadius: unit * 2.5, style: .continuous)
                .fill(tile(chosen: false))
                .overlay(alignment: .leading) {
                    RoundedRectangle(cornerRadius: unit).fill(ink.opacity(look == .clean ? 0.55 : 0.3))
                        .frame(width: inner * 0.45, height: unit * 2.5)
                        .padding(.leading, unit * 3)
                }
                .overlay { if look == .clean { glassRim(unit * 2.5) } }
                .frame(height: unit * (look == .clean ? 10 : 8))
            // The pinned tiles.
            HStack(spacing: unit * (look == .clean ? 2 : 1.5)) {
                ForEach(0..<(look == .clean ? 2 : 3), id: \.self) { index in
                    RoundedRectangle(cornerRadius: unit * 2.5, style: .continuous)
                        .fill(tile(chosen: index == 0 && look == .arc))
                        .overlay { if look == .clean { glassRim(unit * 2.5) } }
                        .overlay {
                            RoundedRectangle(cornerRadius: unit * 0.8)
                                .fill([Color.red, Color.blue, Color.green][index].opacity(0.8))
                                .frame(width: unit * 4, height: unit * 3)
                        }
                }
            }
            .frame(height: unit * (look == .clean ? 12 : 10))
            // Between the tiles and the tabs.
            if look == .clean {
                Line()
                    .stroke(ink.opacity(0.25), style: StrokeStyle(lineWidth: 0.75, dash: [unit * 1.2, unit * 1.2]))
                    .frame(height: 1)
                    .padding(.horizontal, unit * 3)
                row(unit, live: false, plus: true)
            }
            row(unit, live: true)
            row(unit, live: false)
            if look != .clean { row(unit, live: false) }
        }
        .padding(.horizontal, inset)
        .padding(.top, unit * 2)
        .frame(width: width, alignment: .topLeading)
    }

    @ViewBuilder private func topSymbols(_ unit: CGFloat) -> some View {
        let size = unit * (look == .clean ? 5 : 4)
        HStack(spacing: unit * 2.5) {
            if look == .clean { Image(systemName: "sidebar.left") }
            Image(systemName: look == .clean ? "chevron.left" : "arrow.left")
            Image(systemName: look == .clean ? "chevron.right" : "arrow.right")
            Image(systemName: "arrow.clockwise")
        }
        .font(.system(size: size, weight: look == .clean ? .regular : .medium))
        .foregroundStyle(ink.opacity(0.45))
    }

    private func row(_ unit: CGFloat, live: Bool, plus: Bool = false) -> some View {
        HStack(spacing: unit * 2) {
            if plus {
                Image(systemName: "plus").font(.system(size: unit * 4)).foregroundStyle(ink.opacity(0.4))
            } else {
                RoundedRectangle(cornerRadius: unit * 0.8).fill(ink.opacity(live ? 0.45 : 0.25))
                    .frame(width: unit * 4, height: unit * 4)
            }
            RoundedRectangle(cornerRadius: unit).fill(ink.opacity(live ? 0.45 : 0.22))
                .frame(width: unit * (plus ? 14 : 18), height: unit * 2.5)
            Spacer(minLength: 0)
            if plus {
                Image(systemName: "chevron.down").font(.system(size: unit * 3.5)).foregroundStyle(ink.opacity(0.35))
            }
        }
        .padding(.horizontal, unit * 2.5)
        .frame(height: unit * (look == .clean ? 9 : 7.5))
        .background {
            if live {
                RoundedRectangle(cornerRadius: unit * 2.5, style: .continuous)
                    .fill(liveFill)
                    .shadow(color: .black.opacity(look == .arc ? 0.15 : 0), radius: unit, y: unit * 0.3)
                    .overlay { if look == .clean { glassRim(unit * 2.5) } }
            }
        }
    }

    private var liveFill: Color {
        switch look {
        case .arc: return dark ? Color.white.opacity(0.22) : .white.opacity(0.9)
        case .clean: return ink.opacity(dark ? 0.16 : 0.08)
        case .plain: return ink.opacity(dark ? 0.12 : 0.08)
        }
    }

    private func tile(chosen: Bool) -> Color {
        switch look {
        case .arc: return chosen ? .white.opacity(dark ? 0.3 : 0.95) : .white.opacity(dark ? 0.12 : 0.55)
        case .clean: return ink.opacity(dark ? 0.08 : 0.05)
        case .plain: return ink.opacity(dark ? 0.08 : 0.06)
        }
    }

    /// The edge a pane of glass catches the light on.
    private func glassRim(_ corner: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: corner, style: .continuous)
            .strokeBorder(LinearGradient(colors: [.white.opacity(dark ? 0.28 : 0.8), .white.opacity(dark ? 0.06 : 0.25)],
                                         startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: 0, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}

/// A look card's pane of glass on the welcome, the chosen one tinted.
private struct CardGlass: ViewModifier {
    let on: Bool
    let chosen: Bool

    func body(content: Content) -> some View {
        if on {
            content.realGlass(in: RoundedRectangle(cornerRadius: 14, style: .continuous),
                              tint: chosen ? Color.accentColor.opacity(0.18) : nil, interactive: true)
        } else {
            content
        }
    }
}
