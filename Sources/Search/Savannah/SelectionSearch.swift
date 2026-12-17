import AppKit
import SwiftUI
import WebKit

// Select some words on a page and a small Search button comes up over them,
// on the dark Liquid Glass of the floating new tab field (OasisOmnibox), as
// Dia and Arc offer it. A click searches the words with your search engine,
// as the page menu's Search with … does (PageView.onSearch). It goes as soon
// as the selection does, or on a click, a key or a scroll.
//
// The page's side runs in Search's own world, the main frame only, and
// sends nothing but the words and where they lie on the screen, after a
// selection made with the mouse. Words in a field you type in are left
// alone. Tab.swift installs the handler and the script from tagged lines;
// Settings › Links turns it off.

@MainActor
final class SelectionSearch: NSObject, WKScriptMessageHandler {
    static let shared = SelectionSearch()
    static let name = "savannahSelectionSearch"
    /// The global a Chromium page's bridge is, for the script to talk to.
    static let bridgeName = "savannahSelectionSearchBridge"
    nonisolated static let key = "page.selectionSearch"
    /// The most words it offers to search: a selection longer than this is
    /// being copied, not looked up.
    static let longest = 300

    /// Whether the button comes up. Off by default.
    static var wanted: Bool {
        get { Store.settings.bool(forKey: key) }
        set {
            Store.settings.set(newValue, forKey: key)
            if !newValue {
                for button in shared.buttons.allObjects { button.removeFromSuperview() }
                shared.buttons.removeAllObjects()
            }
        }
    }

    private let buttons = NSHashTable<ButtonHost>.weakObjects()

    static let script = """
    (function () {
      if (window.__savannahSelectionSearch) return;
      window.__savannahSelectionSearch = true;
      var shown = false;
      function relay() {
        if (window.webkit && webkit.messageHandlers && webkit.messageHandlers.savannahSelectionSearch)
          return webkit.messageHandlers.savannahSelectionSearch;
        // A Chromium page: its CefBridge (ChromiumPage), the same messages.
        var bridge = window.\(bridgeName);
        if (bridge && bridge.selection) return { postMessage: function (m) { bridge.selection(m).catch(function () {}); } };
        return null;
      }
      function hide() {
        if (!shown) return;
        shown = false;
        var r = relay();
        if (r) r.postMessage({ hide: true });
      }
      function typing(node) {
        var active = document.activeElement;
        if (active && (active.tagName === 'INPUT' || active.tagName === 'TEXTAREA' || active.isContentEditable)) return true;
        var el = node && (node.nodeType === 1 ? node : node.parentElement);
        return !!(el && el.isContentEditable);
      }
      // The page's own popup over a selection (Claude's, Medium's, a
      // translator's): something it shows by the words as they are chosen.
      // Elements added or changed from the mouse going down (some pages put
      // theirs up while the words are still being dragged over) until a
      // moment after it goes up are watched, and what is inside them (a
      // popup shown by a class on its container); one in sight beside the
      // words means the page has its own, and the button stays away, or
      // goes as soon as it comes.
      var changed = [];
      var watching = false;
      var stopping = null;
      var rechecking = null;
      new MutationObserver(function (list) {
        if (!watching) return;
        if (shown && !rechecking) rechecking = setTimeout(function () { rechecking = null; check(0); }, 40);
        for (var i = 0; i < list.length; i++) {
          var m = list[i];
          if (m.type === 'attributes') { if (m.target.nodeType === 1) changed.push(m.target); }
          else for (var j = 0; j < m.addedNodes.length; j++) {
            var n = m.addedNodes[j];
            if (n.nodeType === 1) changed.push(n);
          }
        }
      }).observe(document, { subtree: true, childList: true, attributes: true,
                             attributeFilter: ['style', 'class', 'hidden', 'open', 'data-state', 'aria-hidden'] });
      function pagePopup(box, range) {
        var vw = window.innerWidth, vh = window.innerHeight;
        var seen = new Set(), all = [];
        for (var c = 0; c < changed.length && all.length < 600; c++) {
          var root = changed[c];
          if (seen.has(root)) continue;
          seen.add(root); all.push(root);
          var inner = root.querySelectorAll ? root.querySelectorAll('*') : [];
          for (var k = 0; k < inner.length && k < 150; k++) if (!seen.has(inner[k])) { seen.add(inner[k]); all.push(inner[k]); }
        }
        for (var i = 0; i < all.length; i++) {
          var el = all[i];
          // Not the words' own (a highlight round them, the paragraph they are in).
          if (!el.isConnected || range.intersectsNode(el)) continue;
          var r = el.getBoundingClientRect();
          if (r.width < 12 || r.height < 12 || r.width > vw * 0.8 || r.height > vh * 0.5) continue;
          var cs = getComputedStyle(el);
          if (cs.visibility === 'hidden' || cs.display === 'none' || Number(cs.opacity) < 0.1) continue;
          var near = r.right > box.left - 120 && r.left < box.right + 120
                  && r.bottom > box.top - 140 && r.top < box.bottom + 140;
          if (near) return true;
        }
        return false;
      }
      function check(delay) {
        setTimeout(function () {
          if (!shown) return;
          var s = document.getSelection();
          if (!s || s.rangeCount === 0) return;
          var range = s.getRangeAt(0);
          if (pagePopup(range.getBoundingClientRect(), range)) hide();
        }, delay);
      }
      function show() {
        var s = document.getSelection();
        if (!s || s.isCollapsed || s.rangeCount === 0) { hide(); return; }
        var text = s.toString().replace(/\\s+/g, ' ').trim();
        if (!text || text.length > \(longest) || typing(s.anchorNode)) { hide(); return; }
        var range = s.getRangeAt(0);
        var box = range.getBoundingClientRect();
        if (!box || (box.width === 0 && box.height === 0)) { hide(); return; }
        if (pagePopup(box, range)) { hide(); return; }
        var r = relay();
        if (!r) return;
        shown = true;
        r.postMessage({ text: text, x: box.left, y: box.top, w: box.width, h: box.height,
                        vw: window.innerWidth, vh: window.innerHeight });
        // A page slow to put its own up: looked for again, and the button
        // taken away once it is there.
        check(250); check(700); check(1200);
      }
      document.addEventListener('mouseup', function (e) {
        if (!e.isTrusted || e.button !== 0) return;
        watching = true;
        clearTimeout(stopping);
        stopping = setTimeout(function () { watching = false; changed = []; }, 1500);
        // A moment for the page's own popup to come first.
        setTimeout(show, 150);
      }, true);
      document.addEventListener('mousedown', function (e) {
        if (!e.isTrusted) return;
        hide();
        if (e.button !== 0) return;
        clearTimeout(stopping);
        changed = []; watching = true;
      }, true);
      document.addEventListener('keydown', function (e) { if (e.isTrusted) hide(); }, true);
      document.addEventListener('scroll', hide, { capture: true, passive: true });
      document.addEventListener('selectionchange', function () {
        var s = document.getSelection();
        if (!s || s.isCollapsed) hide();
      });
      window.addEventListener('pagehide', function () { shown = true; hide(); });
    })();
    """

    /// Claims the name on a tab's controller; cleared first, as a name
    /// claimed twice is a crash.
    static func install(on controller: WKUserContentController) {
        release(controller)
        controller.add(shared, contentWorld: Web.world, name: name)
    }

    static func release(_ controller: WKUserContentController) {
        controller.removeScriptMessageHandler(forName: name, contentWorld: Web.world)
    }

    /// What a page said: its words and their box, in the page's own CSS
    /// pixels, with the size of its window on the page.
    struct Selected: Equatable {
        var text: String
        var box: CGRect
        var viewport: CGSize

        init?(_ body: Any) {
            guard let body = body as? [String: Any], body["hide"] == nil,
                  let text = body["text"] as? String,
                  let x = (body["x"] as? NSNumber)?.doubleValue, let y = (body["y"] as? NSNumber)?.doubleValue,
                  let w = (body["w"] as? NSNumber)?.doubleValue, let h = (body["h"] as? NSNumber)?.doubleValue,
                  let vw = (body["vw"] as? NSNumber)?.doubleValue, let vh = (body["vh"] as? NSNumber)?.doubleValue,
                  vw > 0, vh > 0 else { return nil }
            let words = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !words.isEmpty, words.count <= SelectionSearch.longest else { return nil }
            // Words out of sight (scrolled away, or hidden text) have
            // nowhere to put a button by.
            let box = CGRect(x: x, y: y, width: w, height: h)
            guard box.intersects(CGRect(x: 0, y: 0, width: vw, height: vh)) else { return nil }
            self.text = words
            self.box = box
            viewport = CGSize(width: vw, height: vh)
        }
    }

    /// The gap between the words and the button's view, past the room the
    /// view keeps round the button for its shadow, which is gap enough.
    static let gap: CGFloat = 0
    /// How close to the view's edges the button may come.
    static let margin: CGFloat = 0

    /// Where the button's top-left corner goes, from the view's top-left:
    /// centred over the words, under them when there is no room above, and
    /// kept inside the view. The page's pixels are scaled to the view's
    /// points by how wide the page's window is in each, which takes in the
    /// page's zoom.
    static func place(_ selected: Selected, in view: CGSize, button: CGSize) -> CGPoint {
        let scale = view.width / selected.viewport.width
        let box = CGRect(x: selected.box.minX * scale, y: selected.box.minY * scale,
                         width: selected.box.width * scale, height: selected.box.height * scale)
        var x = box.midX - button.width / 2
        var y = box.minY - gap - button.height
        if y < margin { y = box.maxY + gap }
        x = min(max(x, margin), max(margin, view.width - button.width - margin))
        y = min(max(y, margin), max(margin, view.height - button.height - margin))
        return CGPoint(x: x, y: y)
    }

    nonisolated func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        let body = message.body
        MainActor.assumeIsolated {
            guard let page = message.webView as? PageView, message.frameInfo.isMainFrame else { return }
            received(body, over: page) { [weak page] text in page?.onSearch?(text) }
        }
    }

    /// What a page's script said, WebKit's or Chromium's: the button over
    /// `page`, where the words are, or none.
    func received(_ body: Any, over page: NSView, search: @escaping (String) -> Void) {
        let selected = SelectionSearch.wanted ? Selected(body) : nil
        if let selected { show(selected, on: page, search: search) } else { hide(on: page) }
    }

    private func show(_ selected: Selected, on page: NSView, search: @escaping (String) -> Void) {
        let host = button(on: page) ?? {
            let made = ButtonHost(rootView: SelectionSearchButton(text: "", search: {}))
            // Above everything, Chromium's own view among it.
            page.addSubview(made, positioned: .above, relativeTo: nil)
            buttons.add(made)
            return made
        }()
        host.rootView = SelectionSearchButton(text: selected.text) { [weak page, weak host] in
            guard Self.wanted, let page, let host, host.superview === page else { return }
            host.removeFromSuperview()
            search(selected.text)
        }
        let size = host.fittingSize
        let origin = Self.place(selected, in: page.bounds.size, button: size)
        let y = page.isFlipped ? origin.y : page.bounds.height - origin.y - size.height
        host.frame = CGRect(x: origin.x, y: y, width: size.width, height: size.height)
    }

    func hide(on page: NSView) {
        button(on: page)?.removeFromSuperview()
    }

    private func button(on page: NSView) -> ButtonHost? {
        page.subviews.lazy.compactMap { $0 as? ButtonHost }.first
    }

    /// The button's own view, found again by its kind.
    final class ButtonHost: NSHostingView<SelectionSearchButton> {}
}

/// The button: a magnifying glass and Search, white on the dark glass.
struct SelectionSearchButton: View {
    let text: String
    let search: () -> Void
    @State private var shown = false
    @State private var hovering = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: search) {
            HStack(spacing: 7) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                Text("Search")
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(hovering ? 1 : 0.92))
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(SelectionGlass.shape)
        }
        .buttonStyle(.plain)
        .modifier(SelectionGlass())
        .onHover { hovering = $0 }
        .help("Search for “\(text.count > 60 ? String(text.prefix(60)) + "…" : text)”")
        .accessibilityLabel("Search for \(text)")
        .environment(\.colorScheme, .dark)
        .padding(10) // room for the shadow
        .scaleEffect(shown || reduceMotion ? 1 : 0.85)
        .opacity(shown || reduceMotion ? 1 : 0)
        .onAppear { withAnimation(.spring(response: 0.28, dampingFraction: 0.78)) { shown = true } }
    }
}

/// The floating new tab field's glass: the Mac's Liquid Glass in its dark
/// variant, tinted a little darker, from macOS 26; dark and blurred before it.
private struct SelectionGlass: ViewModifier {
    /// A squircle, not a pill.
    static let shape = Squircle.shape(13)

    func body(content: Content) -> some View {
        let shape = Self.shape
        if #available(macOS 26, *) {
            content
                .glassEffect(SwiftUI.Glass.regular.tint(DarkGlass.tint).interactive(), in: shape)
                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
        } else {
            content
                .background(.ultraThinMaterial, in: shape)
                .background(DarkGlass.tint, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
                .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
        }
    }
}
