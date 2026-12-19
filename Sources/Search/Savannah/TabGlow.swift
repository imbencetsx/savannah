import SwiftUI

// [savannah] The tab you're on as Ardia lights it (github.com/ardia-browser/
// ardia, tag v0.2.51: crates/ardia-ui/src/sidebar/row_look.rs
// `row_fill_for` and `glow_shadows`, profile_theme.rs `selected_tab_glow`,
// its Full glow): the theme's selected fill under a half-point hairline,
// and a glow half a point down, the theme's shadow colour blurred as far
// as its radius. Every colour is Ardia's for the space (TabGlowColour.swift).
// Its rows round at a third of their height, at most 10. In place of the
// Liquid Glass pane and the grey.
enum TabGlow {
    nonisolated static let key = "tabs.highlight.glow"

    /// Settings › Glowing tab highlight. Unset, it goes with Soft sidebar.
    @MainActor static var wanted: Bool {
        get { Store.settings.object(forKey: key) as? Bool ?? ArdiaLook.wanted }
        set { Store.settings.set(newValue, forKey: key) }
    }

    /// Titles in the column, where a row is lit.
    @MainActor static func on(_ prefs: Preferences) -> Bool { wanted && prefs.sidebar && !prefs.sideIcons }

    static let hairline: CGFloat = 0.5
    static let glowDrop: CGFloat = 0.5
    static func corner(height: CGFloat) -> CGFloat { min(height / 3, 10) }

    /// Ardia's glide of the light from row to row (active_indicator.rs:
    /// GLIDE_MS, motion's BASE, 150 ms, on EMIL_EASE_OUT).
    static let glide = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.15)

    /// The lit row's ground.
    struct Ground: View {
        @Environment(\.tabGlowBehind) private var behind
        var height: CGFloat = 28

        var body: some View {
            let lit = TabGlow.lit(behind)
            let shape = RoundedRectangle(cornerRadius: TabGlow.corner(height: height), style: .continuous)
            let blur = CGFloat(Double(lit.shadowRadius))
            shape
                .fill(lit.fill.color)
                .overlay {
                    shape.strokeBorder(LinearGradient(colors: [lit.borderTop.color, lit.borderBottom.color],
                                                      startPoint: .top, endPoint: .bottom),
                                       lineWidth: TabGlow.hairline)
                }
                // The glow as Ardia's renderer draws its box shadow (gpui:
                // window.rs paint_shadows, shaders.metal shade_shadow): the
                // row's shape blurred with its blur as the Gaussian's sigma,
                // its tail out to three of them, knocked out under the row
                // itself. SwiftUI's shadow takes the fill's alpha, and under
                // a fill of white at 0.24 it was a quarter of Ardia's.
                .background {
                    shape
                        .fill(lit.shadow.color)
                        .blur(radius: blur)
                        .offset(y: TabGlow.glowDrop)
                        .mask {
                            Rectangle()
                                .padding(-blur * 3)
                                .overlay(shape.fill(.black).blendMode(.destinationOut))
                                .compositingGroup()
                        }
                        .allowsHitTesting(false)
                }
        }
    }

    /// A row under the pointer: the theme's `tab_hover`.
    struct Hover: View {
        @Environment(\.tabGlowBehind) private var behind
        var height: CGFloat = 28

        var body: some View {
            RoundedRectangle(cornerRadius: TabGlow.corner(height: height), style: .continuous)
                .fill(TabGlow.lit(behind).hover.color)
        }
    }

    // MARK: - one light, gliding

    /// Where the lit row is, as the row says it: Ardia's indicator is one,
    /// gliding from row to row (active_indicator.rs), not a ground handed
    /// from one row to the next, which glided up but, going down, jumped.
    struct Mark {
        let tab: AnyHashable
        let anchor: Anchor<CGRect>
        let height: CGFloat
    }

    struct MarkKey: PreferenceKey {
        static let defaultValue: [Mark] = []
        static func reduce(value: inout [Mark], nextValue: () -> [Mark]) { value.append(contentsOf: nextValue()) }
    }

    /// In the lit row, where the ground was: says where it is. In the map of
    /// every space's rows, still and many, the ground itself.
    struct Spot: View {
        @Environment(\.inSpaceMap) private var inMap
        let tab: AnyHashable
        var height: CGFloat = 28

        var body: some View {
            if inMap {
                Ground(height: height)
            } else {
                Color.clear
                    .anchorPreference(key: MarkKey.self, value: .bounds) { [Mark(tab: tab, anchor: $0, height: height)] }
            }
        }
    }

    /// The light under the rows, where the lit row says, gliding there when
    /// another tab is picked; carried with a scroll, it stays put on it.
    fileprivate struct Light: View {
        let marks: [Mark]
        let active: AnyHashable?

        var body: some View {
            GeometryReader { geo in
                if let mark = marks.first(where: { $0.tab == active }) ?? marks.first {
                    let rect = geo[mark.anchor]
                    Ground(height: mark.height)
                        .frame(width: rect.width, height: rect.height)
                        .position(x: rect.midX, y: rect.midY)
                        .animation(Motion.reduced ? nil : TabGlow.glide, value: mark.tab)
                }
            }
            .allowsHitTesting(false)
        }
    }
}

extension View {
    /// The lit tab's light under the column's rows (TabGlow.Light).
    func tabGlowLight(_ browser: Browser) -> some View {
        backgroundPreferenceValue(TabGlow.MarkKey.self) { marks in
            if !marks.isEmpty { TabGlow.Light(marks: marks, active: browser.activeID) }
        }
    }
}
