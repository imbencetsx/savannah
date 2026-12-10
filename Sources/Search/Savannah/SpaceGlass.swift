import Foundation
import SwiftUI

// Each space's own Transparency and Grain (savannah). Search keeps one of
// each for every window (Preferences.glassClear, glassGrain), so moving
// either in one space's Colour picker moved it in all of them. Here a space
// that has had either set keeps its own; one that hasn't wears Settings'
// (which stay the default for every space without its own). GlassGround
// asks for the space it is under (`space:`); the pickers set the space
// they are for.

@MainActor
final class SpaceGlass: ObservableObject {
    static let shared = SpaceGlass()
    static let key = "spaces.glass"

    /// One space's own settings; nil where it wears Settings'.
    struct Levels: Codable, Equatable {
        var clear: Double?
        var grain: Double?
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
