import AppKit
import SwiftUI

// ⌘F, savannah's way: the find bar on the same tuned Liquid Glass as the
// folded sidebar (its tint, Transparency and Glass tuning), centred at the
// top of the page; every match marked down the page's right edge, the
// current one larger and orange; and each step brings the match to the
// middle of the screen and flashes it, so the eye finds it at once.
//
// Search's FindBar, PageFind and the two places the bar is hosted (App.swift
// and PaneStage) hook in here; see PATCHES.md.

enum FindGlass {
    /// The page's side, run in Search's own world with PageFind's script:
    /// `savannahFlash(match)` after a match is selected and scrolled to, and
    /// `savannahMarks(answer, fresh)` on the answer, adding where the
    /// matches lie as fractions of the page's height.
    static let pageScript = #"""
    function savannahFlash(match) {
        try {
            const win = match.win, doc = win.document;
            const box = match.kind === "range" ? match.range.getBoundingClientRect() : match.control.getBoundingClientRect();
            if (!box || (box.width === 0 && box.height === 0)) return;
            let flash = state.savannahFlash;
            if (!flash || flash.doc !== doc) {
                const host = doc.createElement("search-find-flash");
                host.setAttribute("aria-hidden", "true");
                host.style.cssText = "all:initial!important;display:block!important;position:fixed!important;inset:0!important;pointer-events:none!important;z-index:2147483647!important;contain:strict!important;overflow:hidden!important;user-select:none!important;-webkit-user-select:none!important";
                state.fieldHosts.add(host);
                const root = host.attachShadow({ mode: "closed" });
                const ring = doc.createElement("div");
                ring.style.cssText = "position:absolute;box-sizing:border-box;border-radius:6px;opacity:0;"
                    + "background:rgba(255,150,50,0.28);border:2px solid #ff9632;"
                    + "box-shadow:0 0 0 4px rgba(255,150,50,0.30),0 6px 22px rgba(0,0,0,0.28)";
                root.append(ring);
                flash = state.savannahFlash = { doc, host, ring, animation: null };
            }
            if (!flash.host.isConnected) doc.documentElement.append(flash.host);
            const pad = 4;
            const style = flash.ring.style;
            style.left = (box.left - pad) + "px";
            style.top = (box.top - pad) + "px";
            style.width = (box.width + pad * 2) + "px";
            style.height = (box.height + pad * 2) + "px";
            if (flash.animation) flash.animation.cancel();
            let still = false;
            try { still = win.matchMedia("(prefers-reduced-motion: reduce)").matches; } catch (_) {}
            const frames = still
                ? [{ opacity: 0 }, { opacity: 1, offset: 0.15 }, { opacity: 1, offset: 0.7 }, { opacity: 0 }]
                : [{ opacity: 0, transform: "scale(2.4)" },
                   { opacity: 1, transform: "scale(1)", offset: 0.22 },
                   { opacity: 1, transform: "scale(1.12)", offset: 0.32 },
                   { opacity: 1, transform: "scale(1)", offset: 0.42 },
                   { opacity: 1, transform: "scale(1)", offset: 0.75 },
                   { opacity: 0, transform: "scale(1)" }];
            const animation = flash.ring.animate(frames, { duration: 1200, easing: "ease-out", fill: "forwards" });
            flash.animation = animation;
            animation.onfinish = () => {
                if (flash.animation !== animation) return;
                flash.animation = null;
                flash.host.remove();
            };
        } catch (_) {}
    }

    function savannahMarks(result, fresh) {
        try {
            const scroller = document.scrollingElement || document.documentElement;
            const height = scroller.scrollHeight;
            if (!(height > window.innerHeight + 1)) { result.marks = []; return result; }
            const top = (win, y) => {
                let w = win;
                while (w !== w.parent) {
                    const frame = w.frameElement;
                    if (!frame) return null;
                    y += frame.getBoundingClientRect().top + frame.clientTop;
                    w = w.parent;
                }
                return y + (w.scrollY || 0);
            };
            if (fresh || !state.savannahYs || state.savannahYs.length !== state.matches.length
                || state.savannahHeight !== height) {
                state.savannahHeight = height;
                state.savannahYs = state.matches.map(match => {
                    try {
                        const box = match.kind === "range" ? match.range.getBoundingClientRect() : match.control.getBoundingClientRect();
                        const y = top(match.win, box.top + box.height / 2);
                        return y === null ? null : Math.min(1, Math.max(0, y / height));
                    } catch (_) { return null; }
                });
            }
            const seen = new Set();
            result.marks = [];
            for (const y of state.savannahYs) {
                if (y === null) continue;
                const rounded = Math.round(y * 1000) / 1000;
                if (seen.has(rounded)) continue;
                seen.add(rounded);
                result.marks.push(rounded);
            }
            const at = state.savannahYs[state.index];
            if (typeof at === "number") result.at = at;
        } catch (_) { result.marks = []; }
        return result;
    }
    """#

    /// Where the matches lie, as PageFind's script answered them.
    static func marks(_ answer: [String: Any]) -> [Double] {
        ((answer["marks"] as? [Any]) ?? []).compactMap { ($0 as? NSNumber)?.doubleValue }
    }

    static func at(_ answer: [String: Any]) -> Double? {
        (answer["at"] as? NSNumber)?.doubleValue
    }
}

/// The find bar's ground: the folded sidebar's Liquid Glass, tint and
/// tuning, when the window wears Liquid Glass; Search's white otherwise.
struct FindGlassGround: View {
    @ObservedObject var browser: Browser

    var body: some View {
        if browser.glassy && browser.prefs.glassStyle.usesLiquidGlass {
            GeometryReader { geo in
                GlassGround(prefs: browser.prefs, look: browser.wash, floatingCorner: geo.size.height / 2)
            }
            .clipShape(Capsule())
        } else {
            Capsule().fill(Palette.ground)
        }
    }
}

/// Every match, marked down the page's right edge where it lies on the
/// page; the current one larger and orange.
struct FindMarks: View {
    @ObservedObject private var seeking: FindState

    init(browser: Browser) {
        seeking = browser.seeking
    }

    static let width: CGFloat = 10
    private static let match = Color(red: 1, green: 0.8, blue: 0)
    private static let current = Color(red: 1, green: 0.47, blue: 0.1)

    var body: some View {
        let marks = seeking.result?.marks ?? []
        let at = seeking.result?.at
        Canvas { context, size in
            guard !marks.isEmpty else { return }
            func tick(_ y: Double, width: CGFloat, height: CGFloat) -> Path {
                let mid = min(size.height - height / 2, max(height / 2, y * size.height))
                return Path(roundedRect: CGRect(x: size.width - width - 2, y: mid - height / 2, width: width, height: height),
                            cornerRadius: height / 2)
            }
            for y in marks {
                let path = tick(y, width: 6, height: 3)
                context.fill(path, with: .color(Self.match))
                context.stroke(path, with: .color(.black.opacity(0.28)), lineWidth: 0.5)
            }
            if let at {
                let path = tick(at, width: 9, height: 5)
                context.fill(path, with: .color(Self.current))
                context.stroke(path, with: .color(.black.opacity(0.4)), lineWidth: 0.5)
            }
        }
        .frame(width: Self.width)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// The marks over a page in a split (PaneStage): a strip down the page's
/// right edge that takes no clicks.
final class FindMarksHost: NSHostingView<FindMarks> {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}

extension PaneStage {
    /// The find bar's box, centred over the top of the page.
    static func findFrame(on page: CGRect) -> CGRect {
        let width = min(390, page.width)
        return CGRect(x: page.midX - width / 2, y: page.minY, width: width, height: min(60, page.height))
    }

    /// The marks' strip down the page's right edge.
    static func marksFrame(on page: CGRect) -> CGRect {
        CGRect(x: page.maxX - FindMarks.width, y: page.minY, width: FindMarks.width, height: page.height)
    }
}
