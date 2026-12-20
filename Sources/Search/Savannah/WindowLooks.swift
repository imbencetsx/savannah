import SwiftUI

/// savannah's looks handed down a window's content, as one modifier on
/// Search's (App.swift): written out one by one there, they made the chain
/// too long for Swift 6.3 to type-check in time, and the build stopped.
///
/// The values come in already worked out, not the browser itself, so the
/// window's body reading them is what keeps them current, as it did inline.
/// They go on in the order App.swift had them.
struct WindowLooks: ViewModifier {
    let sideGlass: Bool
    let space: UUID
    let hoverAccent: Color
    let glow: TabGlow.Surroundings
    let tab: Tab?
    let cleanLook: Bool
    let popupTint: Color?
    let popupAmount: Double
    let popupLiquid: Bool

    /// `appDark`: the app's appearance, as the window's view reads it, for the lit tab.
    @MainActor init(_ browser: Browser, appDark: Bool) {
        sideGlass = SideGlass.on(browser.prefs)
        space = browser.space.id
        hoverAccent = SideGlass.hoverAccent(browser.wash)
        glow = TabGlow.Surroundings(look: browser.wash, space: browser.washSpace.id, appDark: appDark,
                                    surface: { [browser] in TabGlow.Surface.of(browser, space: $0) },
                                    mix: browser.washMix)
        tab = browser.active
        cleanLook = CleanLook.on(browser.prefs)
        popupTint = ToastTint.colour(for: browser)
        popupAmount = ExactColour.popupAmount(browser)
        popupLiquid = browser.glassy && browser.prefs.glassStyle.usesLiquidGlass
    }

    func body(content: Content) -> some View {
        content
            .environment(\.sideGlass, sideGlass) // Liquid Glass sidebar
            .modifier(SideGlassOpacity(space: space)) // the space's glass controls
            .environment(\.hoverAccent, hoverAccent) // shared by the row and its card
            .modifier(glow) // the lit tab's colours, as Ardia works them out, the swipe's too
            .environment(\.sideGlassTab, tab) // the pane's favicon colour
            .environment(\.cleanLook, cleanLook) // Clean look
            .environment(\.popupTint, popupTint) // popups tinted the space's colour (PopupGlass)
            .environment(\.popupAmount, popupAmount) // as much of it as the window's glass wears (PaneGlass)
            .environment(\.popupLiquid, popupLiquid) // Liquid Glass popups on a Liquid Glass window
    }
}
