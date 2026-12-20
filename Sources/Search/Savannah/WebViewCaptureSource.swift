import AppKit
import WebKit

/// Captures one tab's page for a Spoof Mode tab share, independently of the
/// tab in front and the browser around it. A page taken off screen (another
/// tab chosen) is kept attached to an invisible window so WebKit goes on
/// drawing it; Search taking it back for display ends that.
@MainActor final class WebViewCaptureSource {
    let framing: WebViewCaptureFraming
    private weak var webView: WKWebView?
    private let initialViewSize: CGSize
    private let initialViewportSize: CGSize
    private let displayScale: CGFloat
    private var backgroundWindow: NSWindow?
    private var cursor: WebViewCaptureCursor?
    private let cursorProvider: @MainActor (WKWebView, CGRect) -> WebViewCaptureCursor?
    /// Under Spoof Mode's fullscreen lock, the display size the page is laid
    /// out at for the whole share. The stream has its shape and shows the
    /// whole page, however big the view drawing it is, as oasis's did.
    private let lockedSize: CGSize?
    /// The view's size at the last frame, and when it last changed.
    private var lastViewSize: CGSize?
    private var changedAt: TimeInterval = 0
    private var delivered = false
    /// After the view changes size the page is refitted (a new frame and
    /// zoom) and takes a moment to be drawn so; until then the stream keeps
    /// its last frame, and never shows the step (oasis's frameSettleTime).
    static let settleTime: TimeInterval = 0.6

    init(webView: WKWebView, cursorProvider: @escaping @MainActor (WKWebView, CGRect) -> WebViewCaptureCursor?) throws {
        let rect = Self.viewportRect(webView)
        guard rect.width >= 2, rect.height >= 2 else { throw CaptureError.unavailable }
        self.webView = webView
        self.cursorProvider = cursorProvider
        initialViewSize = webView.bounds.size
        initialViewportSize = rect.size
        displayScale = webView.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1
        let locked = (webView as? PageView)?.spoofDisplay?.size
        lockedSize = locked
        framing = WebViewCaptureFraming(contentSize: locked ?? rect.size)
    }

    /// Whether the stream should keep its last frame for now: the view has
    /// just changed size, or is still changing.
    private func holding(_ size: CGSize) -> Bool {
        let now = Date().timeIntervalSince1970
        if let lastViewSize, abs(lastViewSize.width - size.width) > 0.5 || abs(lastViewSize.height - size.height) > 0.5 {
            changedAt = now
        }
        lastViewSize = size
        return delivered && now - changedAt < Self.settleTime
    }

    /// Thrown while the stream keeps its last frame.
    struct Holding: Error {}

    func frame() async throws -> CGImage {
        guard let webView else { throw CaptureError.unavailable }
        if let backgroundWindow, let window = webView.window, window !== backgroundWindow {
            // Back on screen in the browser: the stand-in window goes.
            backgroundWindow.orderOut(nil)
            self.backgroundWindow = nil
        }
        if webView.window == nil { hostInBackground(webView) }
        if let lockedSize { return try await lockedFrame(webView, size: lockedSize) }
        var rect = Self.viewportRect(webView)
        rect.size.width = min(rect.width, initialViewportSize.width)
        rect.size.height = min(rect.height, initialViewportSize.height)
        guard rect.width >= 2, rect.height >= 2 else { throw CaptureError.unavailable }
        cursor = webView.window === backgroundWindow ? cursorProvider(webView, rect) ?? cursor : cursorProvider(webView, rect)
        let frameCursor = cursor
        let output = framing.scaledSourceSize(rect.size)
        let configuration = WKSnapshotConfiguration()
        configuration.rect = rect
        configuration.snapshotWidth = NSNumber(value: Double(output.width / displayScale))
        // Waiting for a visible-screen update can stall a background tab.
        configuration.afterScreenUpdates = false
        let snapshot = try await webView.takeSnapshot(configuration: configuration)
        guard let image = snapshot.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let fixed = framing.imageOnFixedCanvas(image, sourceSize: output, cursor: frameCursor) else {
            throw CaptureError.unavailable
        }
        return fixed
    }

    /// A frame under the fullscreen lock: the whole view, which has the
    /// display's shape, scaled onto a canvas of that shape.
    private func lockedFrame(_ webView: WKWebView, size lockedSize: CGSize) async throws -> CGImage {
        let rect = Self.viewportRect(webView)
        guard rect.width >= 2, rect.height >= 2 else { throw CaptureError.unavailable }
        if holding(rect.size) { throw Holding() }
        cursor = webView.window === backgroundWindow ? cursorProvider(webView, rect) ?? cursor : cursorProvider(webView, rect)
        let frameCursor = cursor
        let configuration = WKSnapshotConfiguration()
        configuration.rect = rect
        configuration.snapshotWidth = NSNumber(value: Double(CGFloat(framing.width) / displayScale))
        configuration.afterScreenUpdates = false
        let snapshot = try await webView.takeSnapshot(configuration: configuration)
        // Changed while it was taken: the picture may be between two fits.
        if holding(Self.viewportRect(webView).size) { throw Holding() }
        guard let image = snapshot.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let fixed = framing.imageFilling(image, cursor: frameCursor,
                                               cursorScale: CGFloat(framing.width) / rect.width) else {
            throw CaptureError.unavailable
        }
        delivered = true
        return fixed
    }

    /// Search is about to put this same view back on screen.
    func prepareForDisplay() {
        guard let backgroundWindow else { return }
        if let webView, backgroundWindow.contentView === webView {
            webView.removeFromSuperview()
        }
        backgroundWindow.contentView = nil
        backgroundWindow.close()
        self.backgroundWindow = nil
    }

    func close() { prepareForDisplay() }

    private func hostInBackground(_ webView: WKWebView) {
        let window = backgroundWindow ?? NSWindow(
            contentRect: NSRect(origin: .zero, size: initialViewSize),
            styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isExcludedFromWindowsMenu = true
        window.tabbingMode = .disallowed
        window.hasShadow = false
        webView.frame = NSRect(origin: .zero, size: initialViewSize)
        window.contentView = webView
        // Never ordered on screen; it only keeps WebKit drawing.
        backgroundWindow = window
    }

    private static func viewportRect(_ webView: WKWebView) -> CGRect {
        CGRect(x: webView.bounds.minX, y: webView.bounds.minY,
               width: max(0, webView.bounds.width), height: max(0, webView.bounds.height))
    }

    private enum CaptureError: LocalizedError {
        case unavailable
        var errorDescription: String? { "The shared tab's page is not available yet." }
    }
}
