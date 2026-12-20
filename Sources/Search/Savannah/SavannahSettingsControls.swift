import AppKit
import SwiftUI

// [savannah] The controls of savannah's own Settings rows (SavannahSettings):
// Arc mode's switch, Spoof Mode's switches for the find field, Sidebar
// sizing and Glass tuning, their sliders, colour and resets. Settings'
// appearance page hands any id `draws` says yes to here, from one tagged line.
struct SavannahSettingsControl: View {
    let id: String
    @ObservedObject var prefs: Preferences

    static func draws(_ id: String) -> Bool {
        id == ArcMode.key || id == CleanLook.key || id == MenuIcons.key || id == GreyLights.key || id == FloatingAddress.key || id == SideGlass.key || id == "sidebar.sizing" || id == "window.glass.tuning" || id == CleanCopy.key || id == SelectionSearch.key || id == GroupsAmongTabs.key
            || id == QuitAgain.key
            || id == ArdiaLook.key || id == SideGlass.tintKey || id == TabHoverCard.key || id == CardGap.key || id == ArdiaGlass.key || id == TabGlow.key
            || id == AddressGlow.key || id == WelcomeStyle.key
            || id.hasPrefix(SidebarMeasure.idPrefix) || id.hasPrefix(GlassTune.idPrefix)
            || spoofFeatures[id] != nil
    }

    /// Spoof Mode's switches by their Settings id: what the find field
    /// shows for them, as they stand, rather than Always on.
    nonisolated(unsafe) static let spoofFeatures: [String: WritableKeyPath<SpoofSettings, Bool>] = [
        "spoof.stayActive": \.stayActive, "spoof.focus": \.focusVisibility, "spoof.fullscreen": \.fullscreen,
        "spoof.resolutionLock": \.resolutionLock,
        "spoof.keyboard": \.keyboard, "spoof.clipboard": \.clipboardEvents, "spoof.rightClick": \.rightClick,
        "spoof.selection": \.selection, "spoof.screenshare": \.screenshare, "spoof.cursor": \.screenshareCursor,
        "spoof.drm": \.drm, "spoof.os": \.osPlatform, "spoof.browser": \.browserIdentity,
    ]

    var body: some View {
        switch id {
        case ArcMode.key:
            Switch(on: Binding(
                get: { prefs.arcMode },
                set: { on in withAnimation(Motion.glide) { prefs.setArcMode(on) } }
            ))
        case CleanLook.key:
            Switch(on: Binding(
                get: { prefs.cleanLook },
                set: { on in withAnimation(Motion.glide) { prefs.setCleanLook(on) } }
            ))
        case AddressGlow.key:
            Switch(on: Binding(get: { AddressGlow.wanted },
                               set: { _ = SavannahSettings.apply(id, $0, to: prefs) }))
        case WelcomeStyle.key:
            Switch(on: Binding(get: { WelcomeStyle.stage },
                               set: { _ = SavannahSettings.apply(id, $0, to: prefs) }))
        case GreyLights.key:
            Switch(on: Binding(
                get: { GreyLights.wanted },
                set: { on in GreyLights.wanted = on; prefs.objectWillChange.send() }
            ))
        case GroupsAmongTabs.key:
            Switch(on: Binding(
                get: { GroupsAmongTabs.on },
                set: { on in withAnimation(Motion.glide) { GroupsAmongTabs.on = on; prefs.objectWillChange.send() } }
            ))
        case CleanCopy.key:
            Switch(on: Binding(
                get: { CleanCopy.wanted },
                set: { on in CleanCopy.wanted = on; prefs.objectWillChange.send() }
            ))
        case SelectionSearch.key:
            Switch(on: Binding(
                get: { SelectionSearch.wanted },
                set: { on in SelectionSearch.wanted = on; prefs.objectWillChange.send() }
            ))
        case QuitAgain.key:
            Switch(on: Binding(get: { QuitAgain.wanted },
                               set: { _ = SavannahSettings.apply(id, $0, to: prefs) }))
        case ArdiaLook.key:
            Switch(on: Binding(get: { ArdiaLook.wanted },
                               set: { on in withAnimation(Motion.glide) { _ = SavannahSettings.apply(id, on, to: prefs) } }))
        case TabHoverCard.key:
            Switch(on: Binding(get: { TabHoverCard.wanted },
                               set: { _ = SavannahSettings.apply(id, $0, to: prefs) }))
        case TabGlow.key:
            Switch(on: Binding(get: { TabGlow.wanted },
                               set: { on in withAnimation(Motion.quick) { _ = SavannahSettings.apply(id, on, to: prefs) } }))
        case ArdiaGlass.key:
            Switch(on: Binding(get: { ArdiaGlass.wanted },
                               set: { on in withAnimation(Motion.quick) { _ = SavannahSettings.apply(id, on, to: prefs) } }))
        case CardGap.key:
            Picker("Space around the page", selection: Binding(get: { Double(CardGap.points) },
                                                     set: { points in withAnimation(Motion.quick) { _ = SavannahSettings.apply(id, points, to: prefs) } })) {
                ForEach(CardGap.choices, id: \.points) { choice in Text(choice.name).tag(Double(choice.points)) }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .fixedSize()
        case SideGlass.tintKey:
            HStack(spacing: 10) {
                Slider(value: Binding(get: { SideGlass.tintAmount },
                                      set: { SideGlass.tintAmount = $0; prefs.objectWillChange.send() }),
                       in: 0...1) {
                    Text("Glass tint")
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 145)
                Text(SideGlass.tintAmount < 0.005 ? "Off" : "\(Int((SideGlass.tintAmount * 100).rounded())) %")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(Palette.muted)
                    .frame(width: 40, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        case MenuIcons.key:
            Switch(on: Binding(
                get: { MenuIcons.on },
                set: { on in MenuIcons.on = on; prefs.objectWillChange.send() }
            ))
        case FloatingAddress.key:
            Switch(on: $prefs.addressFloats)
        case SideGlass.key:
            Switch(on: Binding(
                get: { prefs.sideGlass },
                set: { on in withAnimation(Motion.quick) { prefs.sideGlass = on } }
            ))
        case "sidebar.sizing":
            Switch(on: Binding(
                get: { prefs.sidebarSizing },
                set: { on in withAnimation(Motion.glide) { prefs.sidebarSizing = on } }
            ))
        case "sidebar.size.reset":
            Pill("Reset") { prefs.resetSidebarSizes() }
        case let id where id.hasPrefix(SidebarMeasure.idPrefix):
            if let measure = SidebarMeasure(settingsID: id) {
                HStack(spacing: 10) {
                    Slider(value: Binding(get: { prefs.sidebarSize(measure) },
                                          set: { prefs.setSidebarSize($0, for: measure) }),
                           in: prefs.sidebarRange(measure), step: 0.5) {
                        Text(measure.title)
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 145)
                    Text(Double(prefs.sidebarSize(measure)).formatted(.number.precision(.fractionLength(0...1))))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 34, alignment: .trailing)
                        .accessibilityHidden(true)
                }
            }
        case "window.glass.tuning":
            Switch(on: Binding(
                get: { prefs.glassTuning },
                set: { on in withAnimation(Motion.quick) { prefs.glassTuning = on } }
            ))
        case GlassTune.resetID:
            Pill("Reset") { prefs.glassTune = .standard }
        case GlassLook.settingsID:
            GlassLookPicker(current: prefs.glassTune) { prefs.glassTune = $0.tune }
        case GlassTune.tintID:
            ColorPicker("Glass colour", selection: Binding(
                get: { prefs.glassTune.tintColour },
                set: { colour in if let hex = GlassTune.hex(NSColor(colour)) { prefs.glassTune.tint = hex } }
            ), supportsOpacity: false)
            .labelsHidden()
        case let id where id.hasPrefix(GlassTune.idPrefix):
            if let knob = GlassKnob(settingsID: id) {
                HStack(spacing: 10) {
                    Slider(value: Binding(get: { prefs.glassTune[knob] }, set: { prefs.glassTune[knob] = $0 }),
                           in: knob.range) {
                        Text(knob.title)
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 145)
                    Text(knob.label(prefs.glassTune[knob]))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Palette.muted)
                        .frame(width: 40, alignment: .trailing)
                        .accessibilityHidden(true)
                }
            }
        case let id where Self.spoofFeatures[id] != nil:
            if let feature = Self.spoofFeatures[id] { SpoofFeatureSwitch(feature: feature) }
        default:
            EmptyView()
        }
    }
}

/// One of Spoof Mode's feature switches, as Settings › Spoof Mode has it.
private struct SpoofFeatureSwitch: View {
    let feature: WritableKeyPath<SpoofSettings, Bool>
    @ObservedObject private var store = SpoofStore.shared

    var body: some View {
        Switch(on: Binding(get: { store.settings[keyPath: feature] },
                           set: { store.settings[keyPath: feature] = $0 }))
            // Resolution lock is Fullscreen lock's: greyed out without it.
            .disabled(feature == \SpoofSettings.resolutionLock && !store.settings.fullscreen)
            .opacity(feature == \SpoofSettings.resolutionLock && !store.settings.fullscreen ? 0.42 : 1)
    }
}

/// What goes over the lines of one of savannah's experimental rows: a warning.
struct SavannahSettingsNote: View {
    let row: String

    var body: some View {
        switch row {
        case "sidebar.sizing":
            ExperimentalNote(text: "These sizes can make rows overlap, or make clicks and drags land on the wrong tab. Use Reset, or turn this off, if anything looks wrong.")
                .padding(.bottom, 4)
        case "window.glass.tuning":
            ExperimentalNote(text: "This changes the Mac's own glass in ways it doesn't promise to keep. Text can get hard to read, and a macOS update can make it look different. Use Reset, or turn this off, if anything looks wrong.")
                .padding(.bottom, 4)
        default:
            EmptyView()
        }
    }
}

/// A short warning over a setting that isn't finished: a red sign and a
/// line on what can go wrong, on a faint red ground.
struct ExperimentalNote: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(.red)
            (Text("Experimental. ").fontWeight(.semibold).foregroundColor(.red)
                + Text(text).foregroundColor(Palette.muted))
                .font(.system(size: 11.5))
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(Color.red.opacity(0.25), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
    }
}
