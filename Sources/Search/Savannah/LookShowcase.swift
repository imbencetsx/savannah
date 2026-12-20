import SwiftUI

// The window's looks. savannah has one now, Roomy (CleanLook), on by
// default: the picker that showed Classic, Card and Roomy side by side is
// gone from Settings and the welcome (20 Dec 2026). WindowLookPicture still
// draws a small window in a look, for the welcome's light and dark pictures.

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
