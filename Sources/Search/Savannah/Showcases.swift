import AppKit
import ImageIO
import SwiftUI

// [savannah] The pictures in Settings: the app itself, photographed over a
// wallpaper and sites of savannah's own (scripts/showcases/take.py), light
// and dark. A page opens with a large one that dissolves into the window's
// top, under its toolbar; a choice of how the browser looks is made on
// pictures of each. Settings.swift calls in here from tagged lines. A build
// without the pictures (swift build, swift test) keeps the drawn ones.

enum Showcases {
    /// The picture a section opens with; nil for one that opens on its rows.
    static func hero(_ page: SettingsPanel.Page) -> String? {
        switch page {
        case .general: return "general"
        case .appearance: return "appearance"
        case .glass: return "glass"
        case .tabs: return "tabs"
        case .browsing: return "browsing"
        case .spaces: return "spaces"
        case .passwords: return "passwords"
        case .privacy: return "privacy"
        case .keyboard: return "keyboard"
        case .whatsNew: return SavannahNews.releases.first?.version == SavannahNews.first ? "hello" : nil
        default: return nil
        }
    }

    static func url(_ name: String, dark: Bool, in bundle: Bundle = .main) -> URL? {
        bundle.url(forResource: "\(name)-\(dark ? "dark" : "light")", withExtension: "heic", subdirectory: "Showcases")
    }

    private static let kept: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        // Settings' own pictures, at the size they're shown: let go of when
        // the Mac wants the memory, and never more than this.
        cache.totalCostLimit = 48 << 20
        return cache
    }()

    /// The picture scaled down once, well, to the pixels it is shown at,
    /// rather than each time it is drawn; never up.
    static func image(_ name: String, dark: Bool, pixels: CGFloat) -> NSImage? {
        let step = max(1, Int((pixels / 128).rounded(.up))) * 128
        let key = "\(name)|\(dark)|\(step)" as NSString
        if let image = kept.object(forKey: key) { return image }
        guard let url = url(name, dark: dark), let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceShouldCacheImmediately: true,
                  kCGImageSourceThumbnailMaxPixelSize: step,
              ] as CFDictionary)
        else { return nil }
        let image = NSImage(cgImage: picture, size: NSSize(width: picture.width, height: picture.height))
        kept.setObject(image, forKey: key, cost: picture.bytesPerRow * picture.height)
        return image
    }
}

/// One of the pictures, filling its frame, in the look around it or in the
/// one it is given.
struct Showcase: View {
    let name: String
    var dark: Bool? = nil
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { box in
            if box.size.width > 1,
               let image = Showcases.image(name, dark: dark ?? (scheme == .dark), pixels: box.size.width * scale) {
                Image(nsImage: image)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
                    .frame(width: box.size.width, height: box.size.height)
                    .clipped()
            }
        }
        .accessibilityHidden(true)
    }
}

/// The picture a section opens with, the pane's whole width: it blurs and
/// fades away towards the top, under the toolbar, as what scrolls there
/// does, and lets go into the pane at its foot.
struct SettingsHero: View {
    let name: String
    @State private var room: CGFloat = 0

    /// The pictures' own shape, and as large as they are sharp.
    static let shape: CGFloat = 2.1
    static let widest: CGFloat = 760
    /// How much of its height goes under the first group.
    static let tuck: CGFloat = 26

    var body: some View {
        ZStack {
            Showcase(name: name)
            // Softer the higher: each blur takes over where the one under
            // it has done all it can.
            blurred(4, until: 0.40)
            blurred(12, until: 0.30)
            blurred(28, until: 0.21)
        }
        .aspectRatio(Self.shape, contentMode: .fit)
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black.opacity(0.45), location: 0.13),
                                   .init(color: .black, location: 0.30), .init(color: .black, location: 0.82),
                                   .init(color: .clear, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
        .mask {
            // In a pane wider than the picture, its sides let go too.
            let side: CGFloat = room > Self.widest ? 40 : 0
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: side)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: side)
            }
        }
        .frame(maxWidth: Self.widest)
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func blurred(_ radius: CGFloat, until end: CGFloat) -> some View {
        Showcase(name: name)
            .blur(radius: radius, opaque: true)
            .mask {
                LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: end * 0.45),
                                       .init(color: .clear, location: end)],
                               startPoint: .top, endPoint: .bottom)
            }
    }
}

/// Over a section's rows, when it has one: its picture, up under the
/// window's toolbar. Stacked by hand: left to the scroll view, a Settings
/// tab laid the rows over the picture.
struct SettingsHeroTop: ViewModifier {
    let page: SettingsPanel.Page
    let searching: Bool
    let inWindow: Bool

    private var name: String? {
        guard !searching, let name = Showcases.hero(page), Showcases.url(name, dark: false) != nil else { return nil }
        return name
    }

    func body(content: Content) -> some View {
        VStack(spacing: 0) {
            if let name {
                SettingsHero(name: name)
                    // The whole pane's width, not the column the rows keep to.
                    .containerRelativeFrame(.horizontal)
                    .frame(width: 0)
                    .padding(.top, inWindow ? -SettingsLook.toolbar : 0)
                    .padding(.bottom, -SettingsHero.tuck)
            }
            // In the window, the section's name over its rows; a tab has it
            // above them all.
            if inWindow, !searching {
                SerifTitle(text: SavannahNews.title(page), size: 40)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 10)
            }
            content
                // Clear of the toolbar's soft edge, which the picture is
                // meant to go under and a first row isn't.
                .padding(.top, inWindow ? (searching ? 24 : 14) : name == nil ? 0 : 8)
                // The Mac's hairlines start with the words.
                .environment(\.ruleInset, SettingsLook.native(inWindow: inWindow) ? 14 : 0)
        }
    }
}

/// The picture of one choice: the app's own where the build has them, else
/// the one drawn for it.
struct ChoicePicture<Drawn: View>: View {
    let shot: String
    @ViewBuilder let drawn: () -> Drawn

    var body: some View {
        if Showcases.url(shot, dark: false) != nil { Showcase(name: shot) } else { drawn() }
    }
}

/// Light, dark, or for Auto the two across a slant, whatever Settings is
/// drawn in now.
struct LookShot: View {
    let look: Look

    static var there: Bool { Showcases.url("look", dark: false) != nil && Showcases.url("look", dark: true) != nil }

    var body: some View {
        switch look {
        case .light: Showcase(name: "look", dark: false)
        case .dark: Showcase(name: "look", dark: true)
        default:
            ZStack {
                Showcase(name: "look", dark: false)
                Showcase(name: "look", dark: true).mask(Slant())
            }
        }
    }

    private struct Slant: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.width * 0.62, y: 0))
                path.addLine(to: CGPoint(x: rect.maxX, y: 0))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.width * 0.38, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }
}

/// Choices as pictures large enough to choose by, two or three to a line,
/// sharing its whole width: a ring in the accent colour around the one
/// picked, its name and a tick under it.
struct BigPictures<Option: Hashable>: View {
    let options: [(Option, String, AnyView)]
    @Binding var selection: Option
    @State private var over: Option?

    /// Three on one line; two, or four in two lines.
    static func columns(_ count: Int) -> Int { count == 3 ? 3 : 2 }

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14), count: Self.columns(options.count)), spacing: 14) {
            ForEach(options, id: \.0) { option, title, picture in
                let on = option == selection
                let edge = RoundedRectangle(cornerRadius: 11, style: .continuous)
                Button { withAnimation(Motion.settle) { selection = option } } label: {
                    VStack(spacing: 7) {
                        Color.clear
                            .aspectRatio(1.6, contentMode: .fit)
                            .overlay { picture }
                            .clipShape(edge)
                            .overlay(edge.strokeBorder(Color.primary.opacity(0.1), lineWidth: 1))
                            .shadow(color: .black.opacity(over == option && !on ? 0.16 : 0.07), radius: over == option ? 7 : 3, y: 2)
                            .padding(4)
                            .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous)
                                .strokeBorder(on ? SettingsLook.accent : .clear, lineWidth: 3))
                        HStack(spacing: 5) {
                            if on {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(SettingsLook.accent)
                            }
                            Text(title).foregroundStyle(on ? .primary : .secondary)
                        }
                        .font(.system(size: 12, weight: on ? .semibold : .regular))
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in
                    if inside { over = option } else if over == option { over = nil }
                }
                .animation(Motion.quick, value: over)
                .accessibilityLabel(title)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
