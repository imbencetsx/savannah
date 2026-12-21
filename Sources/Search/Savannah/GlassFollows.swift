import AppKit

// [savannah] The hole in the window's glass (GlassPanes) follows the page.
// Search makes the glass whole again when the page is laid out, which a page
// carried to the window's other side at its own size never is: the sidebar
// moved from left to right came to lie over the old hole, with the bare
// desktop in it. So once a hole is cut, the page's view and those it sits in
// are watched for a move, and the hole is measured again a moment later for
// a move no view is told of (a slide drawn by its layer).
@MainActor
final class GlassFollower {
    private var watched: [NSView] = []
    private var tokens: [NSObjectProtocol] = []

    /// Watch `stage` and everything it sits in, up to the window's content.
    func follow(_ stage: NSView, moved: @escaping @MainActor () -> Void) {
        var chain: [NSView] = []
        var view: NSView? = stage
        while let at = view { chain.append(at); view = at.superview }
        guard chain != watched else { return }
        stop()
        watched = chain
        tokens = chain.map { view in
            view.postsFrameChangedNotifications = true
            return NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: view, queue: nil) { _ in
                MainActor.assumeIsolated { moved() }
            }
        }
    }

    func stop() {
        tokens.forEach(NotificationCenter.default.removeObserver)
        tokens = []; watched = []
    }

    deinit { tokens.forEach(NotificationCenter.default.removeObserver) }
}

extension GlassPanes {
    /// A hole was just cut: whole again as soon as the page moves off it.
    func followPage() {
        guard let stage = Self.stageShown else { return }
        follower.follow(stage) { [weak self] in
            guard let self, self.hole != nil else { return }
            self.unsettle()
        }
        let cut = hole
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.calm) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let cut, self.hole == cut else { return }
                if self.pageHole() != cut { self.unsettle() }
            }
        }
    }
}
