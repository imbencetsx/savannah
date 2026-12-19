import AppKit
import SwiftUI

// The window's glass as Ardia draws its own (savannah): Settings › Glass ›
// Smoky glass, or a space's own Glass: Smoky in its Colour…. From Ardia's source (github.com/ardia-browser/ardia:
// third_party/gpui/gpui_macos/src/window/backdrop.rs and
// crates/ardia-theme/src/profile_theme.rs), from the back:
//
// 1. The Mac's own blur of what is behind the window, an NSVisualEffectView
//    blending behind the window, in Ardia's material: the private dark one
//    (29) in dark mode, the HUD's (13) in light. No Liquid Glass, and
//    nothing scaled: the blur is the material's.
// 2. A base of black (white in light mode), Pass-through × 0.35 × the
//    colour's layer, the layer held to a half (Pass-through × the layer in
//    light mode); a space with no colour, Ardia's plain base, black at 0.4
//    or white at 0.8.
// 3. The space's colours, as much as 1 − Pass-through × (1 − layer), the
//    layer 0.2 + 0.55 × Intensity.
// 4. Grain.
//
// Intensity and Pass-through blur are each space's own (SpaceGlass), set in
// its colour picker in place of Transparency; Ardia's defaults are 0.6 and
// all the way.
enum ArdiaGlass {
    /// Settings › Glass › Smoky glass, for spaces that haven't chosen
    /// (SpaceGlass.ardia): off, Glass style's (Transparency, Grain and
    /// Glass tuning). Unset, it goes with Soft sidebar (ArdiaLook).
    nonisolated static let key = "look.ardia.glass"

    @MainActor static var wanted: Bool {
        get { Store.settings.object(forKey: key) as? Bool ?? ArdiaLook.wanted }
        set { Store.settings.set(newValue, forKey: key) }
    }

    /// Settings' choice, for a space that hasn't made its own.
    @MainActor static var byDefault: Bool { wanted }

    /// Ardia's glass for SPACE (its own Frosted or Liquid, else Settings'),
    /// the window being glass.
    @MainActor static func on(_ prefs: Preferences, space: UUID? = nil) -> Bool {
        prefs.glass && SpaceGlass.shared.ardia(space)
    }

    static let defaultIntensity = 0.6
    static let defaultPassThrough = 1.0

    /// Ardia's private dark material (its VibrancyMaterial::PrivateDark).
    static let darkMaterial = 29

    static func material(dark: Bool) -> NSVisualEffectView.Material {
        dark ? NSVisualEffectView.Material(rawValue: darkMaterial) ?? .underWindowBackground : .hudWindow
    }

    private static func unit(_ value: Double) -> Double { min(max(value, 0), 1) }

    /// The colour's layer at an Intensity (Ardia's arc_layer_alpha).
    static func layer(_ intensity: Double) -> Double { 0.2 + 0.55 * unit(intensity) }

    /// How much of the colours lies on the glass (Ardia's layer_alpha).
    static func colourAlpha(intensity: Double, passThrough: Double) -> Double {
        1 - unit(passThrough) * (1 - layer(intensity))
    }

    /// The black (white) under the colours (Ardia's underlay_alpha).
    static func baseAlpha(intensity: Double, passThrough: Double, dark: Bool) -> Double {
        let held = min(layer(intensity), 0.5)
        return unit(passThrough) * (dark ? 0.35 * held : held)
    }

    /// The base with no colour of the space's own (Ardia's
    /// window_background_base_tint).
    static func plainBase(dark: Bool) -> Double { dark ? 0.4 : 0.8 }
}
