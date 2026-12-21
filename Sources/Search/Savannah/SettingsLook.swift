import AppKit
import SwiftUI

// [savannah] Settings as Ardia has its own: each section's symbol in the
// rail, the one open filled in the Mac's accent colour, bold
// headings, grouped cards, and the choices that change how the browser
// looks shown as small live pictures to pick from. Settings.swift calls in
// here from tagged lines (the rail's rows, the heading, a group's top).
// The pictures are savannah's own drawings in Ardia's manner, not copies.

/// What every choice in Settings is marked with: the Mac's accent colour.
enum SettingsLook {
    static var accent: Color { .accentColor }
    /// The pane behind the cards: a breath darker than the cards, so each
    /// group reads as one box, as in System Settings and Ardia.
    static var pane: Color { Palette.wash.opacity(0.55) }
    /// A test run's `settings go ID`: Settings goes to that row, as from
    /// Find a setting (Bench.swift).
    static let probeGo = Notification.Name("savannah.settings.go")
}

/// A section's symbol in the rail, plain, in the row's own ink, as the
/// Mac's own sidebars draw theirs.
struct SettingsPageTile: View {
    let page: SettingsPanel.Page
    var size: CGFloat = 20

    var body: some View {
        Image(systemName: page.icon)
            .font(.system(size: size * 0.62, weight: .medium))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

// MARK: - pictures at the top of a group

/// The pictures a group of Settings opens with, if it has any: the choice
/// they make is then a picture, not a row.
struct SettingsGroupTop: View {
    let group: String
    @ObservedObject var prefs: Preferences
    /// The window's, for the space Glass is set for.
    var browser: Browser? = nil

    static func has(_ group: String) -> Bool { group == "glass" || group == "tablook" }

    var body: some View {
        switch group {
        case "glass":
            if let browser { GlassForSpace(browser: browser, prefs: prefs) } else { GlassChoice.picker(prefs) }
        case "tablook": TabHighlight.picker(prefs)
        default: EmptyView()
        }
    }
}

/// A caption over pictures, as Ardia has "Theme" over its three.
struct PicturesCaption: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 11.5))
            .foregroundStyle(Palette.muted)
            .padding(.leading, 2)
    }
}

/// The window's glass, picked by how it looks: none, the Mac's frosted
/// blur, its Liquid Glass, or Ardia's smoky glass.
enum GlassChoice: String, CaseIterable, Hashable {
    case off, frosted, liquid, smoky

    var title: String {
        switch self {
        case .off: return "Off"
        case .frosted: return "Frosted"
        case .liquid: return "Liquid Glass"
        case .smoky: return "Smoky"
        }
    }

    static var offered: [GlassChoice] {
        allCases.filter { $0 != .liquid || GlassStyle.liquidAvailable }
    }

    /// The glass SPACE wears, or with none, what Settings gives a space
    /// that hasn't chosen.
    @MainActor static func current(_ prefs: Preferences, space: UUID? = nil) -> GlassChoice {
        guard prefs.glass else { return .off }
        if space.map({ SpaceGlass.shared.ardia($0) }) ?? ArdiaGlass.wanted { return .smoky }
        return prefs.glassStyle.usesLiquidGlass ? .liquid : .frosted
    }

    /// Chosen for SPACE: Smoky or not is the space's own; Off, and Frosted
    /// or Liquid Glass, are the window's, so every space's. With no space,
    /// for the spaces that haven't chosen.
    @MainActor func choose(_ prefs: Preferences, space: UUID? = nil) {
        switch self {
        case .off:
            prefs.glass = false
        case .frosted, .liquid:
            if !prefs.glass { prefs.glass = true }
            if let space { SpaceGlass.shared.ardiaBinding(space).wrappedValue = false }
            else { _ = SavannahSettings.apply(ArdiaGlass.key, false, to: prefs) }
            prefs.glassStyle = self == .liquid ? .liquid : .frosted
        case .smoky:
            if !prefs.glass { prefs.glass = true }
            if let space { SpaceGlass.shared.ardiaBinding(space).wrappedValue = true }
            else { _ = SavannahSettings.apply(ArdiaGlass.key, true, to: prefs) }
        }
    }

    @MainActor static func picker(_ prefs: Preferences, space: UUID? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PicturesCaption(text: "What's behind the window, through the sidebar")
            Pictures(options: offered.map { choice in (choice, choice.title, AnyView(ChoicePicture(shot: "glass-\(choice.rawValue)") { GlassPicture(choice: choice) })) },
                     selection: Binding(get: { current(prefs, space: space) }, set: { $0.choose(prefs, space: space) }))
        }
    }
}

/// The space Settings › Appearance › Glass is setting: the one in front,
/// unless another is picked over the pictures. Each space keeps its own
/// glass, so one space's never clashes with another's.
@MainActor
final class GlassSpace: ObservableObject {
    static let shared = GlassSpace()
    @Published var picked: UUID?

    static func space(_ browser: Browser) -> UUID {
        if let picked = shared.picked, browser.spaces.contains(where: { $0.id == picked }) { return picked }
        return browser.spaceID
    }

    /// Transparency for the space: its own; for a Smoky one, which has no
    /// Transparency, how little of its colour shows (Intensity turned round).
    static func clear(_ browser: Browser, _ prefs: Preferences) -> Binding<Double> {
        let space = space(browser)
        let glass = SpaceGlass.shared
        guard glass.ardia(space) else { return glass.clearBinding(space, prefs) }
        let intensity = glass.intensityBinding(space)
        return Binding(get: { 1 - intensity.wrappedValue }, set: { intensity.wrappedValue = 1 - $0 })
    }
}

/// Over the glass pictures: which space they set, then the pictures.
struct GlassForSpace: View {
    @ObservedObject var browser: Browser
    @ObservedObject var prefs: Preferences
    @ObservedObject private var pick = GlassSpace.shared
    @ObservedObject private var glass = SpaceGlass.shared

    var body: some View {
        let space = GlassSpace.space(browser)
        VStack(alignment: .leading, spacing: 10) {
            if browser.spaces.count > 1 {
                HStack(spacing: 8) {
                    Text("Space")
                        .font(.system(size: 12.5, weight: .medium))
                    Picker("Space", selection: Binding(get: { space }, set: { pick.picked = $0 })) {
                        ForEach(browser.spaces) { item in
                            Label {
                                Text(item.name + (item.id == browser.spaceID ? " (this one)" : ""))
                            } icon: {
                                Image(systemName: "circle.fill").foregroundStyle(Spaces.colours[min(max(item.colour, 0), Spaces.colours.count - 1)])
                            }
                            .tag(item.id)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .fixedSize()
                    Spacer(minLength: 0)
                }
                PicturesCaption(text: "Each space keeps its own glass and Transparency. Off, and Frosted or Liquid Glass, are for every space.")
            }
            GlassChoice.picker(prefs, space: space)
        }
        .onChange(of: browser.spaceID) { _, _ in pick.picked = nil }
    }
}

/// The desktop behind a picture: warm colours and a bright spot, so glass
/// over it shows what it does to them.
struct PictureDesktop: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 1.0, green: 0.55, blue: 0.3), Color(red: 0.93, green: 0.27, blue: 0.55),
                                    Color(red: 0.42, green: 0.35, blue: 0.95)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Color(red: 1.0, green: 0.86, blue: 0.3)).frame(width: 26).offset(x: -24, y: 10)
            Circle().fill(Color(red: 0.2, green: 0.85, blue: 0.75)).frame(width: 18).offset(x: -6, y: -14)
        }
    }
}

/// A window in miniature over the desktop, its sidebar of the glass chosen.
private struct GlassPicture: View {
    let choice: GlassChoice

    var body: some View {
        ZStack {
            PictureDesktop()
            HStack(spacing: 0) {
                column.frame(width: 28)
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(Color.white)
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 3) {
                            Capsule().fill(Color.black.opacity(0.18)).frame(width: 22, height: 3)
                            Capsule().fill(Color.black.opacity(0.1)).frame(width: 30, height: 2.5)
                            Capsule().fill(Color.black.opacity(0.1)).frame(width: 26, height: 2.5)
                        }
                        .padding(5)
                    }
                    .padding(2.5)
            }
            .background { if choice == .off { Palette.wash } }
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(Color.white.opacity(0.35), lineWidth: 0.5))
            .padding(.vertical, 6)
            .padding(.horizontal, 7)
        }
    }

    @ViewBuilder private var column: some View {
        let rows = VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 1.5) {
                ForEach(0..<3) { _ in Circle().fill(Color.white.opacity(0.7)).frame(width: 2.5, height: 2.5) }
            }
            .padding(.bottom, 2)
            RoundedRectangle(cornerRadius: 1.5).fill(Color.white.opacity(0.55)).frame(height: 4)
            Capsule().fill(Color.white.opacity(0.4)).frame(width: 14, height: 2.5)
            Capsule().fill(Color.white.opacity(0.4)).frame(width: 18, height: 2.5)
            Spacer(minLength: 0)
        }
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        switch choice {
        case .off:
            rows.environment(\.colorScheme, .light).colorMultiply(Color.black.opacity(0.35))
        case .frosted:
            rows.background(.regularMaterial)
        case .liquid:
            if #available(macOS 26, *) {
                rows.glassEffect(.regular, in: Rectangle())
            } else {
                rows.background(.thinMaterial)
            }
        case .smoky:
            rows.background { ZStack { Rectangle().fill(.thickMaterial); Color(red: 0.17, green: 0.16, blue: 0.15).opacity(0.78) } }
        }
    }
}

/// How the tab you're on is lit in the sidebar: grey, a pane of Liquid
/// Glass that slides from tab to tab, or Ardia's soft white glow.
enum TabHighlight: String, CaseIterable, Hashable {
    case grey, glass, glow

    var title: String {
        switch self {
        case .grey: return "Grey"
        case .glass: return "Liquid Glass"
        case .glow: return "Glow"
        }
    }

    static var offered: [TabHighlight] { allCases.filter { $0 != .glass || LiquidTab.available } }

    @MainActor static func current(_ prefs: Preferences) -> TabHighlight {
        if TabGlow.wanted { return .glow }
        return LiquidTab.available && prefs.liquidTabs ? .glass : .grey
    }

    @MainActor func choose(_ prefs: Preferences) {
        _ = SavannahSettings.apply(TabGlow.key, self == .glow, to: prefs)
        if LiquidTab.available { prefs.liquidTabs = self == .glass }
    }

    @MainActor static func picker(_ prefs: Preferences) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PicturesCaption(text: "The tab you're on")
            Pictures(options: offered.map { lit in (lit, lit.title, AnyView(ChoicePicture(shot: "lit-\(lit.rawValue)") { TabHighlightPicture(highlight: lit) })) },
                     selection: Binding(get: { current(prefs) }, set: { $0.choose(prefs) }))
        }
    }
}

private struct TabHighlightPicture: View {
    let highlight: TabHighlight

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.55, green: 0.66, blue: 0.95), Color(red: 0.72, green: 0.6, blue: 0.93)],
                           startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 4) {
                row(lit: false)
                row(lit: true)
                row(lit: false)
            }
            .padding(.horizontal, 8)
        }
    }

    @ViewBuilder private func row(lit: Bool) -> some View {
        let words = HStack(spacing: 3) {
            RoundedRectangle(cornerRadius: 1).fill(Color.white.opacity(lit ? 0.95 : 0.7)).frame(width: 4, height: 4)
            Capsule().fill(Color.white.opacity(lit ? 0.95 : 0.65)).frame(width: lit ? 30 : 24, height: 2.5)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 4)
        .frame(height: 10)
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        if !lit {
            words
        } else {
            switch highlight {
            case .grey:
                words.background(Color.black.opacity(0.14), in: shape)
            case .glass:
                if #available(macOS 26, *) {
                    words.glassEffect(.regular, in: shape)
                } else {
                    words.background(.ultraThinMaterial, in: shape)
                }
            case .glow:
                words
                    .colorMultiply(Color(red: 0.3, green: 0.3, blue: 0.45))
                    .background(Color.white.opacity(0.92), in: shape)
                    .overlay(shape.strokeBorder(Color.white, lineWidth: 0.5))
                    .shadow(color: Color.white.opacity(0.9), radius: 3)
            }
        }
    }
}

/// How far the page sits from the window's edges and the sidebar, each
/// as a window in miniature.
struct CardGapPictures: View {
    @ObservedObject var prefs: Preferences

    var body: some View {
        Pictures(options: CardGap.choices.map { choice in
            (Double(choice.points), choice.name, AnyView(ChoicePicture(shot: "gap-\(Int(choice.points))") { CardGapPicture(points: choice.points) }))
        }, selection: Binding(get: { Double(CardGap.points) }, set: { points in
            withAnimation(Motion.quick) { _ = SavannahSettings.apply(CardGap.key, points, to: prefs) }
        }))
    }
}

private struct CardGapPicture: View {
    let points: CGFloat

    var body: some View {
        // The gap at half the window's own: 8 points read as 4.
        let gap = points / 2
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 1.5) {
                    ForEach(0..<3) { _ in Circle().fill(Palette.ink.opacity(0.25)).frame(width: 2.5, height: 2.5) }
                }
                .padding(.bottom, 2)
                Capsule().fill(Palette.ink.opacity(0.4)).frame(width: 16, height: 2.5)
                Capsule().fill(Palette.ink.opacity(0.2)).frame(width: 14, height: 2.5)
                Capsule().fill(Palette.ink.opacity(0.2)).frame(width: 12, height: 2.5)
                Spacer(minLength: 0)
            }
            .padding(4)
            .frame(width: 26, alignment: .leading)
            RoundedRectangle(cornerRadius: max(1, gap * 0.9), style: .continuous)
                .fill(Palette.ground)
                .shadow(color: .black.opacity(0.08), radius: 1, y: 0.5)
                .padding(.vertical, gap)
                .padding(.trailing, gap)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.wash)
    }
}

/// Glass tuning's looks as small pictures: the desktop through each.
struct GlassLookTiles: View {
    let current: GlassTune
    let choose: (GlassLook) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(GlassLook.allCases) { look in
                let on = GlassLook.of(current) == look
                Button { withAnimation(Motion.quick) { choose(look) } } label: {
                    VStack(spacing: 4) {
                        GlassTunePicture(tune: look.tune)
                            .frame(width: 46, height: 30)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Palette.hairline, lineWidth: 1))
                            .padding(2)
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(on ? SettingsLook.accent : .clear, lineWidth: 2))
                        Text(look.title)
                            .font(.system(size: 10.5, weight: on ? .medium : .regular))
                            .foregroundStyle(on ? Palette.ink : Palette.muted)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(look.help)
                .accessibilityLabel(look.title)
                .accessibilityValue(on ? "Chosen" : "")
                .accessibilityHint(look.help)
            }
        }
    }
}

/// The desktop as a tuning would show it: blurred, its colour and light
/// moved, the tuning's colour laid over.
struct GlassTunePicture: View {
    let tune: GlassTune

    var body: some View {
        ZStack {
            PictureDesktop()
                .blur(radius: 2 + tune.blur * 3, opaque: true)
                .saturation(tune.saturation)
                .brightness(tune.brightness * 0.6)
            Color(nsColor: GlassTune.colour(hex: tune.tint) ?? .systemBlue).opacity(tune.tintAmount * 0.8)
        }
    }
}

/// Behind the pages: the soft pane, or in a window of its own the Mac's
/// window ground, as System Settings has it.
struct SettingsPaneGround: View {
    let inWindow: Bool
    var body: some View {
        if inWindow { Color(nsColor: .windowBackgroundColor) } else { SettingsLook.pane }
    }
}

/// Left out where `when` holds.
struct SettingsDropped: ViewModifier {
    let when: Bool
    @ViewBuilder func body(content: Content) -> some View {
        if !when { content }
    }
}

/// The Mac's own switch, small, named after its row for VoiceOver.
struct NativeSwitch: View {
    @Binding var on: Bool
    let label: String?
    var body: some View {
        Toggle(label ?? "", isOn: $on)
            .toggleStyle(.switch)
            .labelsHidden()
            .controlSize(.small) // as System Settings' rows
    }
}
