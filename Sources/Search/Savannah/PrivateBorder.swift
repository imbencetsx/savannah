import AppKit
import SwiftUI

// A private window, told at a glance (savannah): a dashed line round the
// window's edge, on its corners, while it is private or shows a private tab.
// Nothing is kept from a private window, and the line says so before a
// page is typed into it. Full screen has no edge to draw it on.
//
// Search's window view draws it over everything from one tagged line
// (App.swift), and it takes no clicks.

struct PrivateBorder: View {
    @ObservedObject var browser: Browser
    let window: NSWindow?
    @Environment(\.colorScheme) private var scheme

    static let width: CGFloat = 1.5
    static let dash: [CGFloat] = [6, 5]

    /// Whether the window wears it: private, or showing a private tab.
    @MainActor static func shows(_ browser: Browser) -> Bool {
        !browser.fullScreen && (browser.privateWindow || browser.active?.shy == true)
    }

    /// The window's own corner, so the line follows its edge.
    @MainActor static func corner(_ browser: Browser, _ window: NSWindow?) -> CGFloat {
        if browser.squareCorners { return 0 }
        return window.map { WindowCorners.roundedRadius(of: $0) } ?? Metrics.cardRadius
    }

    var body: some View {
        if Self.shows(browser) {
            RoundedRectangle(cornerRadius: max(0, Self.corner(browser, window) - 1), style: .continuous)
                .inset(by: 1)
                .strokeBorder(scheme == .dark ? Color.white.opacity(0.42) : Color.black.opacity(0.34),
                              style: StrokeStyle(lineWidth: Self.width, dash: Self.dash))
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .ignoresSafeArea()
                .transition(.opacity)
        }
    }
}
