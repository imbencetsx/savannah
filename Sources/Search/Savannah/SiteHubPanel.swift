import AppKit
import SwiftUI

// [savannah] The address bar's panel (SiteHub.swift) in a popover of
// Liquid Glass, hung from the address bar's button, where Search hangs its
// site card (SiteCardPanel, SiteCard.swift). AppKit draws the glass and
// keeps the arrow on the button as the window or the column moves, even
// near a screen's edge. A pin's square opens the same panel in Search's
// own card window (SiteCardPanel.toggle with `hub`). SiteCardPanel counts
// this popover as its card: shown, its tab, put away with it.
@MainActor
enum SiteHubPanel {
    /// The panel's corners in a card window.
    static let corner: CGFloat = 16
    private static var popover: NSPopover?
    private static var closed: Any?
    private static var resign: Any?
    private static var clicks: Any?
    /// What the panel was opened from: an extension pressed in the panel
    /// hangs its popup from it (SiteHub).
    static weak var button: NSView?

    static var isShown: Bool { popover?.isShown == true }
    static var window: NSWindow? { popover?.contentViewController?.view.window }

    /// From the address bar's button: the panel, or put away if it is up.
    /// A click anywhere but the panel, the button again, or Escape puts it away.
    static func toggle(for tab: Tab, in browser: Browser, from button: NSView) {
        guard !isShown else { return SiteCardPanel.hide() }
        guard button.window != nil, !button.bounds.isEmpty else { return }
        SiteCardPanel.hide()

        let popover = NSPopover()
        popover.animates = !Motion.reduced
        let controller = NSViewController()
        let host = SiteCardPanel.FirstClick(rootView: AnyView(SiteHub(browser: browser, tab: tab, close: SiteCardPanel.hide).fixedSize()))
        host.frame.size = host.fittingSize
        controller.view = host
        popover.contentViewController = controller
        popover.contentSize = host.frame.size
        host.onResize = { [weak popover] size in
            guard let popover, popover.isShown, size.width > 0, size.height > 0,
                  size != popover.contentSize else { return }
            popover.contentSize = size
        }

        self.popover = popover
        self.button = button
        SiteCardPanel.shownTab = tab
        closed = NotificationCenter.default.addObserver(forName: NSPopover.didCloseNotification, object: popover, queue: .main) { _ in
            MainActor.assumeIsolated { SiteCardPanel.hide() }
        }
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .maxY)
        resign = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { SiteCardPanel.hide() }
        }
        clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown]) { [weak button] event in
            let consume = MainActor.assumeIsolated {
                if event.type == .keyDown {
                    guard event.keyCode == 53, event.window != nil else { return false }
                    SiteCardPanel.hide()
                    return true
                }
                // The button's own click toggles it; the panel's is the panel's.
                let onButton = button.map { $0.window === event.window && $0.bounds.contains($0.convert(event.locationInWindow, from: nil)) } ?? false
                if event.window !== window, !onButton { SiteCardPanel.hide() }
                return false
            }
            return consume ? nil : event
        }
    }

    /// Put away, from SiteCardPanel.hide.
    static func hide() {
        button = nil
        if let clicks { NSEvent.removeMonitor(clicks) }
        clicks = nil
        if let resign { NotificationCenter.default.removeObserver(resign) }
        resign = nil
        if let closed { NotificationCenter.default.removeObserver(closed) }
        closed = nil
        let closing = popover
        popover = nil
        closing?.close()
    }
}
