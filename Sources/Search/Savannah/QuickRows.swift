import SwiftUI

// [savannah] Tabs that close, open or move close up the column on a short
// ease-out, not on Search's settle spring: the spring went on moving for
// half a second, thirty frames of the column laid out again on the main
// thread for every ⌘W, where 0.16 s is ten, over before a missed one shows
// (Search's own reasoning for Motion.light, there only on low power).
extension Motion {
    static var reflow: Animation? {
        reduced ? nil : .easeOut(duration: 0.16)
    }
}

// [savannah] A space's page loaded while the pointer rests on its button:
// by the click it is drawn, where it began to load only halfway through
// the slide (Browser.showAhead). A pass over the buttons on the way
// elsewhere wakes nothing: only a pointer kept there a moment.
@MainActor
enum SpaceWarm {
    static let wait: TimeInterval = 0.12
    private static var due: DispatchWorkItem?

    static func hover(_ on: Bool, space id: UUID, in browser: Browser) {
        due?.cancel()
        due = nil
        guard on else { return }
        let work = DispatchWorkItem { [weak browser] in
            MainActor.assumeIsolated { browser?.warmSpace(id) }
        }
        due = work
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: work)
    }
}

extension Browser {
    /// The tab space `id` opens on, woken if it sleeps or was never built,
    /// as showAhead wakes it on the way in. Its row only if it is in memory
    /// with a tab in front: nothing is read from disk, and no blank is made.
    func warmSpace(_ id: UUID) {
        guard id != spaceID, spaceComing == nil, let kept = parked[id], kept.active != nil else { return }
        let row = arrivingRow(id)
        guard let front = row.active.flatMap({ active in row.tabs.first { $0.id == active } }),
              front.pending != nil else { return }
        _ = front.wake()
    }
}

// [savannah] A space a click or a key brought in is taken as its rows come
// to rest, while nothing on screen moves: left for 0.8 s, as a swipe's is
// (for a quick next stroke), it was taken as the pointer set off for a tab
// or the key or click after came, and that is when its work showed, the
// hover and the click held up behind it. A key or click meanwhile takes it
// first anyway (SpaceSwipe.interrupted). A long row keeps Search's wait:
// taken that soon, its column was still scrolling itself into place, and
// built a second lot of rows for it (200 tabs: 160 rows, not 95).
extension SpaceSwipe {
    static let longRow = 60

    static func landClicked(_ browser: Browser, _ id: UUID) -> TimeInterval {
        (browser.parked[id]?.tabs.count ?? 0) > longRow ? 0.8 : 0.15
    }
}
