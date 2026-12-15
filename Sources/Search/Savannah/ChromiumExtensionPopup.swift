import AppKit
import CefKit

// [savannah] An extension's popup over a Chromium tab: its `default_popup`
// page, loaded in Chromium in the tab's own profile, in a popover that hangs
// from the extension's button (or the window's top right corner without
// one). Chromium opens popups itself only in its own windows, with its own
// toolbar; savannah draws its own, so it opens them here. The page is the
// extension's own and talks to its worker as in Chrome; it is sized to its
// content as Chrome sizes popups, 25 to 800 points wide and up to 600
// tall, and window.close() closes it. Closing parks its view as a closing
// tab's is parked (ChromiumPage.closingWindow) until Chromium has let go.
@MainActor
final class ChromiumExtensionPopup: NSObject, CefPageDelegate, NSPopoverDelegate {
    /// The one up, if any: a second replaces it.
    private(set) static var current: ChromiumExtensionPopup?

    let page: CefPage
    let view: CefWindowedPageView
    let extensionID: String
    private var popover: NSPopover?
    private var measuring: Timer?
    private var closed = false
    /// A side panel's size, kept; a popup follows its content.
    private let fixed: NSSize?

    init(url: URL, for host: ChromiumPage, fixed: NSSize? = nil) {
        self.fixed = fixed
        var configuration = CefPage.Configuration()
        configuration.profile = host.page.profile
        configuration.backgroundColor = .white
        page = CefPage(url: url, configuration: configuration)
        view = CefWindowedPageView(page: page)
        extensionID = url.host() ?? ""
        super.init()
        page.delegate = self
    }

    /// Up over `browser`'s window, from `anchor` when there is one.
    func show(in browser: Browser, from anchor: NSView? = nil) {
        Self.current?.close()
        Self.current = self
        let size = fixed ?? NSSize(width: 360, height: 420)
        let controller = NSViewController()
        controller.view = NSView(frame: NSRect(origin: .zero, size: size))
        view.frame = controller.view.bounds
        view.autoresizingMask = [.width, .height]
        controller.view.addSubview(view)
        let popover = NSPopover()
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = controller
        popover.contentSize = size
        popover.delegate = self
        self.popover = popover
        if let anchor, anchor.window != nil {
            popover.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .maxY)
        } else if let content = browser.window?.contentView {
            let corner = NSRect(x: content.bounds.maxX - 60, y: content.isFlipped ? 8 : content.bounds.maxY - 8, width: 1, height: 1)
            popover.show(relativeTo: corner, of: content, preferredEdge: .minY)
        }
        guard fixed == nil else { return }
        measuring = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.measure() }
        }
    }

    /// Chrome's sizing: the content's, within 25…800 by 25…600.
    nonisolated static func fitted(width: Double, height: Double) -> NSSize {
        NSSize(width: min(800, max(25, width.rounded(.up))), height: min(600, max(25, height.rounded(.up))))
    }

    private func measure() {
        guard !closed, let popover else { return }
        Task { @MainActor in
            let script = "JSON.stringify([Math.max(document.documentElement.scrollWidth, document.body ? document.body.scrollWidth : 0), Math.max(document.documentElement.scrollHeight, document.body ? document.body.scrollHeight : 0)])"
            guard let text = try? await page.evaluateJavaScript(script) as? String,
                  let data = text.data(using: .utf8),
                  let pair = try? JSONSerialization.jsonObject(with: data) as? [Double], pair.count == 2,
                  pair[0] > 0, pair[1] > 0 else { return }
            let size = Self.fitted(width: pair[0], height: pair[1])
            if abs(size.width - popover.contentSize.width) > 1 || abs(size.height - popover.contentSize.height) > 1 {
                popover.contentSize = size
            }
        }
    }

    func close() {
        guard !closed else { return }
        closed = true
        measuring?.invalidate()
        measuring = nil
        if Self.current === self { Self.current = nil }
        let popover = popover
        self.popover = nil
        if page.state != .closed {
            view.removeFromSuperview()
            view.frame = ChromiumPage.closingWindow.contentLayoutRect
            ChromiumPage.closingWindow.contentView?.addSubview(view)
        }
        popover?.close()
        Self.closing.append(self)
        page.close(force: true)
        if page.state == .closed { released() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.released() }
    }

    private static var closing: [ChromiumExtensionPopup] = []

    private func released() {
        guard Self.closing.contains(where: { $0 === self }) else { return }
        view.page = nil
        view.removeFromSuperview()
        page.delegate = nil
        Self.closing.removeAll { $0 === self }
    }

    // MARK: CefPageDelegate

    func pageDidClose(_ page: CefPage) {
        // window.close() from the popup, or the close asked for above.
        if closed { DispatchQueue.main.async { [self] in released() } } else { close() }
    }

    // MARK: NSPopoverDelegate

    func popoverDidClose(_ notification: Notification) {
        close()
    }
}
