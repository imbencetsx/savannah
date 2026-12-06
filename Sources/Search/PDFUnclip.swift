import WebKit

// Export as PDF on a page whose content scrolls inside a box (idea 1762).
//
// createPDF takes the document's own length. A web app, a bank's statement
// or a mail reader keeps the document one window tall and scrolls a box
// inside it instead, so the PDF held what was on screen and stopped there.
// When the document doesn't scroll and a box in it does, that box and the
// boxes around it are let out to their full height for the moment WebKit
// draws the PDF, and put back as they were, scroll position included. A
// page that scrolls itself is exported as before, untouched.
//
// Run in Search's own world (Web.world): the page sees the styles change for
// that moment, never the script or what it keeps to put them back.

@MainActor
enum PDFUnclip {
    /// Lets the page's scrolling box out; true if there was one. What it
    /// changed is kept in the script's world for `restore`.
    static let unclip = """
    const root = document.scrollingElement || document.documentElement;
    if (!document.body || root.scrollHeight > innerHeight + 2) return false;
    let box = null, extra = 0;
    for (const el of document.body.querySelectorAll('*')) {
        if (el.clientHeight < innerHeight * 0.25) continue;
        const over = el.scrollHeight - el.clientHeight;
        if (over <= extra || over <= 2) continue;
        const y = getComputedStyle(el).overflowY;
        if (y !== 'auto' && y !== 'scroll' && y !== 'overlay') continue;
        box = el; extra = over;
    }
    if (!box) return false;
    const kept = [];
    for (let el = box; el; el = el.parentElement) {
        kept.push([el, el.getAttribute('style'), el.scrollTop, el.scrollLeft]); // [savannah] across too
        const s = el.style;
        s.setProperty('overflow', 'visible', 'important');
        s.setProperty('height', 'auto', 'important');
        s.setProperty('max-height', 'none', 'important');
        const position = getComputedStyle(el).position;
        if (position === 'fixed' || position === 'absolute') s.setProperty('bottom', 'auto', 'important');
    }
    window.__searchPDFKept = kept;
    return true;
    """

    /// Puts back every style `unclip` changed, and the scroll positions.
    static let restore = """
    const kept = window.__searchPDFKept || [];
    delete window.__searchPDFKept;
    for (const [el, style] of kept) {
        if (style === null) el.removeAttribute('style'); else el.setAttribute('style', style);
    }
    for (const [el, , top, left] of kept) { el.scrollTop = top; el.scrollLeft = left || 0; } // [savannah]
    return kept.length;
    """

    static func unclip(_ web: WKWebView, then go: @escaping (Bool) -> Void) {
        web.callAsyncJavaScript(unclip, arguments: [:], in: nil, in: Web.world) { result in
            if case .success(let value) = result { go((value as? Bool) ?? false) } else { go(false) }
        }
    }

    static func restore(_ web: WKWebView, then go: @escaping () -> Void) {
        web.callAsyncJavaScript(restore, arguments: [:], in: nil, in: Web.world) { _ in go() }
    }

    // [savannah] begin: one export of a page at a time. Two at once let the
    // second unclip what the first had, and the first put back the second's.
    private static var waiting: [ObjectIdentifier: [(@escaping () -> Void) -> Void]] = [:]

    /// `work` once every export of this page before it is done; it calls
    /// what it is given when its page is put back.
    static func inTurn(_ web: WKWebView, _ work: @escaping (_ done: @escaping () -> Void) -> Void) {
        let id = ObjectIdentifier(web)
        if waiting[id] != nil { waiting[id]?.append(work); return }
        waiting[id] = []
        run(id, work)
    }

    private static func run(_ id: ObjectIdentifier, _ work: @escaping (@escaping () -> Void) -> Void) {
        var ran = false
        work {
            guard !ran else { return }
            ran = true
            if var next = waiting[id], !next.isEmpty {
                let first = next.removeFirst()
                waiting[id] = next
                run(id, first)
            } else {
                waiting[id] = nil
            }
        }
    }
    // [savannah] end
}
