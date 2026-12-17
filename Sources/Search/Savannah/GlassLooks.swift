import SwiftUI

// [savannah] Looks for Glass tuning, one click each: the knobs set together
// to a glass people know (Settings › Glass tuning, and a space's own).
// Smoky is Ardia's sidebar: frosted all the way, little colour of what is
// behind left in it, dark and almost solid, a breath of warmth through it.
// A look only sets the knobs; moving one after makes the look your own.
enum GlassLook: String, CaseIterable, Identifiable {
    case mac, ardia, smoky, frosted, clear

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mac: return "Mac"
        case .ardia: return "Ardia"
        case .smoky: return "Smoky"
        case .frosted: return "Frosted"
        case .clear: return "Clear"
        }
    }

    var help: String {
        switch self {
        case .mac: return "The glass as the Mac draws it"
        case .ardia: return "Blurred hard and smoky, the desktop's colours soft through it, as Ardia's sidebar"
        case .smoky: return "Dark, frosted and almost solid"
        case .frosted: return "Frosted all the way, a little lighter"
        case .clear: return "Barely blurred, what is behind the window in full colour"
        }
    }

    var tune: GlassTune {
        switch self {
        case .mac:
            return .standard
        case .ardia:
            return GlassTune(blur: 2.7, saturation: 0.72, brightness: -0.36, tintAmount: 0.35, tint: "#252A37")
        case .smoky:
            return GlassTune(blur: 2, saturation: 0.4, brightness: 0, tintAmount: 1, tint: "#2B2925")
        case .frosted:
            return GlassTune(blur: 1.8, saturation: 0.7, brightness: 0.2, tintAmount: 0, tint: GlassTune.standard.tint)
        case .clear:
            return GlassTune(blur: 0.35, saturation: 1.25, brightness: 0, tintAmount: 0, tint: GlassTune.standard.tint)
        }
    }

    /// The look a tuning is, if it is one.
    static func of(_ tune: GlassTune) -> GlassLook? {
        let tint = GlassTune.colour(hex: tune.tint)
        return allCases.first { look in
            let preset = look.tune
            return preset.sameKnobs(tune) && (preset.tintAmount == 0 || GlassTune.colour(hex: preset.tint) == tint)
        }
    }

    static let settingsID = GlassTune.idPrefix + "looks"
}

extension GlassTune {
    /// The same blur, saturation, brightness and colour strength (the
    /// colour itself aside, which shows nothing at none).
    func sameKnobs(_ other: GlassTune) -> Bool {
        GlassKnob.allCases.allSatisfy { abs(self[$0] - other[$0]) < 0.005 }
    }
}

/// The looks as a row of small choices, the one the tuning is marked.
struct GlassLookPicker: View {
    let current: GlassTune
    var compact = false
    let choose: (GlassLook) -> Void

    var body: some View {
        HStack(spacing: compact ? 4 : 6) {
            ForEach(GlassLook.allCases) { look in
                let on = GlassLook.of(current) == look
                Button { withAnimation(Motion.quick) { choose(look) } } label: {
                    Text(look.title)
                        .font(.system(size: compact ? 10 : 11, weight: on ? .semibold : .medium))
                        .padding(.horizontal, compact ? 7 : 9)
                        .padding(.vertical, compact ? 3 : 4)
                        .background(Capsule().fill(on ? Color.primary.opacity(0.18) : Color.primary.opacity(0.06)))
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(on ? 0.25 : 0.1), lineWidth: 0.5))
                        .contentShape(Capsule())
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
