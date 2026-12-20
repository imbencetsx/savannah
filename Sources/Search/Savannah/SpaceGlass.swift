import AppKit
import Foundation
import SwiftUI

// Each space's own Transparency, Grain and Glass tuning (savannah). Search
// keeps one of each for every window (Preferences.glassClear, glassGrain,
// and savannah's glassTune), so moving one in one space's Colour picker
// moved it in all of them. Here a space that has had one set keeps its
// own; one that hasn't wears Settings' (which stay the default for every
// space without its own). GlassGround asks for the space it is under
// (`space:`); the pickers set the space they are for.
//
// A space's own tuning counts with Settings' Glass tuning switch off too:
// the switch is for the tuning every space wears.

@MainActor
final class SpaceGlass: ObservableObject {
    static let shared = SpaceGlass()
    static let key = "spaces.glass"

    /// One space's own settings; nil where it wears Settings'.
    struct Levels: Codable, Equatable {
        var clear: Double?
        var grain: Double?
        var controlOpacity: Double?
        /// Blur, saturation, brightness and a colour of the space's own.
        var tune: GlassTune?
        /// Ardia's glass (ArdiaGlass): how much of the colour, and how
        /// much of the desktop through it.
        var intensity: Double?
        var passThrough: Double?
        /// Frosted (Ardia's) glass or Liquid (savannah's own); nil is
        /// Settings' choice.
        var ardia: Bool?
    }

    @Published private(set) var levels: [UUID: Levels]
    private let store: UserDefaults

    init(store: UserDefaults = Store.settings) {
        self.store = store
        levels = Self.read(store)
    }

    /// The space's Transparency: its own, or Settings'.
    func clear(_ space: UUID?, _ prefs: Preferences) -> Double {
        space.flatMap { levels[$0]?.clear } ?? prefs.glassClear
    }

    /// The space's Grain: its own, or Settings'.
    func grain(_ space: UUID?, _ prefs: Preferences) -> Double {
        space.flatMap { levels[$0]?.grain } ?? prefs.glassGrain
    }

    // A visible pane on spaces that haven't moved the slider. An explicit
    // zero leaves the marks alone, with no glass or specular edge.
    nonisolated static let defaultControlOpacity = 0.65

    func controlOpacity(_ space: UUID) -> Double {
        min(1, max(0, levels[space]?.controlOpacity ?? Self.defaultControlOpacity))
    }

    /// The space's Glass tuning: its own, or Settings' (none while
    /// Settings' switch is off).
    func tune(_ space: UUID?, _ prefs: Preferences) -> GlassTune {
        space.flatMap { levels[$0]?.tune } ?? prefs.activeGlassTune
    }

    func hasOwnTune(_ space: UUID) -> Bool { levels[space]?.tune != nil }

    /// The space's own tuning, or nil for Settings' again.
    func setTune(_ tune: GlassTune?, for space: UUID) {
        levels[space, default: Levels()].tune = tune
        if levels[space] == Levels() { levels[space] = nil }
        save()
    }

    /// One slider of the space's tuning, from 0 to 1 across the knob's
    /// range. The first move starts from what the space wears now.
    func tuneBinding(_ knob: GlassKnob, _ space: UUID, _ prefs: Preferences) -> Binding<Double> {
        let range = knob.range
        return Binding(get: { (self.tune(space, prefs)[knob] - range.lowerBound) / (range.upperBound - range.lowerBound) },
                       set: { unit in
                           var tune = self.tune(space, prefs)
                           tune[knob] = range.lowerBound + min(1, max(0, unit)) * (range.upperBound - range.lowerBound)
                           self.setTune(tune, for: space)
                       })
    }

    func tintBinding(_ space: UUID, _ prefs: Preferences) -> Binding<Color> {
        Binding(get: { self.tune(space, prefs).tintColour },
                set: { colour in
                    guard let hex = GlassTune.hex(NSColor(colour)) else { return }
                    var tune = self.tune(space, prefs)
                    tune.tint = hex
                    // A colour picked shows: none at all lies on otherwise.
                    if tune.tintAmount == 0 { tune.tintAmount = 0.5 }
                    self.setTune(tune, for: space)
                })
    }

    /// The space's Intensity and Pass-through blur on Ardia's glass: its
    /// own, or Ardia's defaults.
    func intensity(_ space: UUID?) -> Double {
        space.flatMap { levels[$0]?.intensity } ?? ArdiaGlass.defaultIntensity
    }

    func passThrough(_ space: UUID?) -> Double {
        space.flatMap { levels[$0]?.passThrough } ?? ArdiaGlass.defaultPassThrough
    }

    /// Whether the space's glass is Frosted (Ardia's), its own choice or
    /// Settings'.
    func ardia(_ space: UUID?) -> Bool {
        space.flatMap { levels[$0]?.ardia } ?? ArdiaGlass.byDefault
    }

    func ardiaBinding(_ space: UUID) -> Binding<Bool> {
        Binding(get: { self.ardia(space) }, set: { value in
            self.levels[space, default: Levels()].ardia = value
            self.save()
        })
    }

    func intensityBinding(_ space: UUID) -> Binding<Double> {
        Binding(get: { self.intensity(space) }, set: { value in
            self.levels[space, default: Levels()].intensity = min(1, max(0, value))
            self.save()
        })
    }

    func passThroughBinding(_ space: UUID) -> Binding<Double> {
        Binding(get: { self.passThrough(space) }, set: { value in
            self.levels[space, default: Levels()].passThrough = min(1, max(0, value))
            self.save()
        })
    }

    func setClear(_ value: Double, for space: UUID) {
        levels[space, default: Levels()].clear = min(1, max(0, value))
        save()
    }

    func setGrain(_ value: Double, for space: UUID) {
        levels[space, default: Levels()].grain = min(1, max(0, value))
        save()
    }

    /// The saved space list is authoritative, even when no window owns the deletion.
    func forgetRemoved(keeping spaces: Set<UUID>) {
        guard levels.keys.contains(where: { !spaces.contains($0) }) else { return }
        levels = levels.filter { spaces.contains($0.key) }
        save()
    }

    /// Bindings for a picker of the space's own.
    func clearBinding(_ space: UUID, _ prefs: Preferences) -> Binding<Double> {
        Binding(get: { self.clear(space, prefs) }, set: { self.setClear($0, for: space) })
    }

    func grainBinding(_ space: UUID, _ prefs: Preferences) -> Binding<Double> {
        Binding(get: { self.grain(space, prefs) }, set: { self.setGrain($0, for: space) })
    }

    func controlOpacityBinding(_ space: UUID) -> Binding<Double> {
        Binding(get: { self.controlOpacity(space) }, set: { value in
            self.levels[space, default: Levels()].controlOpacity = min(1, max(0, value))
            self.save()
        })
    }

    private func save() {
        let flat = Dictionary(uniqueKeysWithValues: levels.map { ($0.key.uuidString, $0.value) })
        if let data = try? JSONEncoder().encode(flat) { store.set(data, forKey: Self.key) }
    }

    private static func read(_ store: UserDefaults) -> [UUID: Levels] {
        guard let data = store.data(forKey: key),
              let flat = try? JSONDecoder().decode([String: Levels].self, from: data) else { return [:] }
        return Dictionary(uniqueKeysWithValues: flat.compactMap { key, value in UUID(uuidString: key).map { ($0, value) } })
    }
}
