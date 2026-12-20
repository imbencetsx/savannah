import AppKit
import CefKit

// [savannah] A new Chromium page's view comes on screen blank white, before
// Chromium has drawn its first frame into it; WebKit's is dark from the
// start. In a dark window a dark cover lies over a new page's view until
// the page says it has painted (ChromiumCanvas's hold, held dark, through
// `bridgeName`), or `longest` has gone.
@MainActor
final class ChromiumVeil {
    static let bridgeName = "savannahCanvasBridge"
    /// However the page fares, the cover is gone by then.
    static let longest: TimeInterval = 2.5

    private let cover = NSView()
    private weak var host: NSView?
    private var timer: Timer?
    private let started = Date()

    init(over host: NSView, colour: NSColor) {
        self.host = host
        cover.wantsLayer = true
        cover.layer?.backgroundColor = colour.cgColor
        cover.autoresizingMask = [.width, .height]
        raise()
        // Chromium puts its view into the host once the host is in a window,
        // above the cover: the cover goes back on top until it goes.
        timer = Timer.scheduledTimer(withTimeInterval: 0.02, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if Date().timeIntervalSince(self.started) > Self.longest { self.lift() } else { self.raise() }
            }
        }
    }

    var isUp: Bool { cover.superview != nil }

    private func raise() {
        guard let host else { return lift() }
        cover.frame = host.bounds
        if host.subviews.last !== cover { host.addSubview(cover, positioned: .above, relativeTo: nil) }
    }

    /// The page has painted: the cover goes.
    func lift() {
        timer?.invalidate()
        timer = nil
        cover.removeFromSuperview()
    }
}
