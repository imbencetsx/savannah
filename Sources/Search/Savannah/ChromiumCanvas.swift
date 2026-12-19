import AppKit
import CefKit

// [savannah] What a Chromium page shows where nothing is painted yet: while
// it loads, as it reloads, before its first frame. Chromium's canvas is
// white by default, so in a dark window an empty or reloading page flashed
// white where WebKit's stays dark grey. In a dark window the canvas is
// WebKit's dark grey too; and since the canvas is also what a page with no
// background of its own lies on, `script` gives such a page, one with dark
// words on nothing, its white back once it is there, as WebKit draws it.
// Until its document is in, a page is held dark, as WebKit holds it, rather
// than showing the white a site paints before its styles come.
enum ChromiumCanvas {
    /// WebKit's ground behind a page in a dark window.
    static let dark = NSColor(srgbRed: 30 / 255, green: 30 / 255, blue: 30 / 255, alpha: 1)

    /// Whether a window of this appearance is dark.
    static func isDark(_ appearance: NSAppearance?) -> Bool {
        appearance?.bestMatch(from: [.aqua, .darkAqua, .vibrantDark, .vibrantLight]).map { $0 == .darkAqua || $0 == .vibrantDark } ?? false
    }

    /// The canvas for a page in a window of this appearance.
    static func colour(dark: Bool) -> NSColor { dark ? Self.dark : .white }

    /// A page with no background of its own and dark words gets white under
    /// them, at the least specificity, so any background the page sets wins;
    /// checked once it has loaded, as stylesheets come late. Before that, the
    /// page is held dark.
    static let script = """
    (() => {
      if (window.__savannahCanvas) return;
      window.__savannahCanvas = true;
      // A site paints its page white before its own styles and theme
      // arrive; WebKit shows none of that, so neither does this: the page
      // stays dark until its document is in and its own background is dark,
      // or, a light page, until it has loaded (at most 2.5 seconds).
      const root = document.documentElement;
      if (root) {
        const hold = document.createElement('style');
        hold.textContent = 'html{background:rgb(30,30,30)!important}body{visibility:hidden!important}';
        root.appendChild(hold);
        // Painted, dark: the cover over a new page's view can go
        // (ChromiumVeil).
        const told = (tries) => {
          const bridge = window.\(ChromiumVeil.bridgeName);
          if (bridge && bridge.painted) { try { bridge.painted({}).catch(() => {}); } catch (e) {} return; }
          if (tries < 40) setTimeout(() => told(tries + 1), 25);
        };
        requestAnimationFrame(() => requestAnimationFrame(() => told(0)));
        let held = true;
        const release = () => {
          if (!held) return;
          held = false;
          requestAnimationFrame(() => requestAnimationFrame(() => hold.remove()));
        };
        const opaque = (el) => {
          if (!el) return null;
          const n = (getComputedStyle(el).backgroundColor.match(/[\\d.]+/g) || []).map(Number);
          return n.length >= 3 && (n.length < 4 || n[3] > 0.5) ? n : null;
        };
        // The page's own ground, the hold set aside to look.
        const light = () => {
          hold.disabled = true;
          const n = opaque(document.documentElement) || opaque(document.body);
          hold.disabled = false;
          return !!n && 0.299 * n[0] + 0.587 * n[1] + 0.114 * n[2] > 140;
        };
        const settle = () => {
          if (!held) return;
          if (!light()) return release();
          setTimeout(settle, 100);
        };
        document.addEventListener('DOMContentLoaded', () => requestAnimationFrame(settle));
        addEventListener('load', () => setTimeout(release, 50));
        setTimeout(release, 2500);
      }
      let style = null;
      const clear = (el) => {
        if (!el) return true;
        const c = getComputedStyle(el).backgroundColor;
        return c === 'transparent' || /^rgba\\(.*,\\s*0\\)$/.test(c);
      };
      const darkInk = (el) => {
        const n = (getComputedStyle(el).color.match(/[\\d.]+/g) || ['0', '0', '0']).map(Number);
        return 0.299 * n[0] + 0.587 * n[1] + 0.114 * n[2] < 128;
      };
      const check = () => {
        const root = document.documentElement;
        if (!root) return;
        if (style) style.disabled = true;
        const white = clear(root) && clear(document.body) && darkInk(document.body || root);
        if (white && !style) {
          style = document.createElement('style');
          style.textContent = ':where(html){background-color:#fff}';
          (document.head || root).prepend(style);
        }
        if (style) style.disabled = !white;
      };
      addEventListener('load', () => { check(); setTimeout(check, 1000); });
    })();
    """
}
