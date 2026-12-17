import SwiftUI

// A space's own Glass tuning in its colour picker (savannah): blur,
// saturation, brightness and a colour of its own over the glass, as
// Settings › Glass tuning sets them for every space (GlassTune.swift).
// Folded under one line until opened; a space without its own shows what
// it wears from Settings, and the first move makes it its own. "Use
// Settings'" gives it back. Kept in SpaceGlass with its Transparency and
// Grain.

struct SpaceGlassTuning: View {
    @ObservedObject var browser: Browser
    let id: UUID
    @ObservedObject private var spaceGlass = SpaceGlass.shared
    @State private var open = false

    static let symbols: [GlassKnob: String] = [
        .saturation: "paintpalette", .brightness: "sun.max", .tintAmount: "drop.fill",
    ]

    private var own: Bool { spaceGlass.hasOwnTune(id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    withAnimation(Motion.quick) { open.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .rotationEffect(.degrees(open ? 90 : 0))
                        Text("Glass tuning")
                            .font(.system(size: 11, weight: .medium))
                        Text(own ? "This space's" : "From Settings")
                            .font(.system(size: 10))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                    .foregroundStyle(.white.opacity(0.8))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Glass tuning")
                .accessibilityValue(own ? "This space's own" : "From Settings")
                .accessibilityHint(open ? "Hides the glass tuning" : "Shows the glass tuning")
                Spacer(minLength: 0)
                if open && own {
                    Button("Use Settings'") { spaceGlass.setTune(nil, for: id) }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                        .help("This space wears Settings' glass tuning again")
                }
            }
            if open {
                GlassLookPicker(current: spaceGlass.tune(id, browser.prefs), compact: true) { look in
                    spaceGlass.setTune(look.tune, for: id)
                }
                .transition(.opacity)
                ForEach(GlassKnob.allCases.filter { $0 != .blur }) { knob in
                    HStack(spacing: 6) {
                        WaveSlider(value: spaceGlass.tuneBinding(knob, id, browser.prefs),
                                   symbol: Self.symbols[knob] ?? "circle", name: knob.title, wavy: false)
                        if knob == .tintAmount {
                            ColorPicker("Glass colour", selection: spaceGlass.tintBinding(id, browser.prefs), supportsOpacity: false)
                                .labelsHidden()
                                .fixedSize()
                                .help("The colour that lies over this space's glass")
                        }
                        Text(knob.label(spaceGlass.tune(id, browser.prefs)[knob]))
                            .font(.system(size: 10).monospacedDigit())
                            .foregroundStyle(.white.opacity(0.55))
                            .frame(width: 34, alignment: .trailing)
                    }
                }
                .transition(.opacity)
            }
        }
    }
}
