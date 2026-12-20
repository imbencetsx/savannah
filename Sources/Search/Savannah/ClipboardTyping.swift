import AppKit
import WebKit

enum ClipboardTypingSpeed {
    static let preferenceKey = "spoof.typingSpeed"
    static let defaultMultiplier = 1.0
    static let range = 0.1...10.0

    static func normalized(_ multiplier: Double) -> Double {
        guard multiplier.isFinite, multiplier > 0 else { return defaultMultiplier }
        return min(max(multiplier, range.lowerBound), range.upperBound)
    }

    static func savedMultiplier(in defaults: UserDefaults = Store.settings) -> Double {
        normalized(defaults.object(forKey: preferenceKey) as? Double ?? defaultMultiplier)
    }

    static func scaledDelay(milliseconds: Int, multiplier: Double) -> UInt64 {
        UInt64(Double(milliseconds) / normalized(multiplier) * 1_000_000)
    }
}

/// How far a run has got, apart from ClipboardTyping itself so that only
/// the sidebar's typing row redraws with each character.
@MainActor
final class ClipboardTypingProgress: ObservableObject {
    @Published fileprivate(set) var typed = 0
    @Published fileprivate(set) var total = 0
    var fraction: Double { total > 0 ? Double(typed) / Double(total) : 0 }
}

/// Types the clipboard into the focused field one character at a time,
/// through the native text input path, on any page (ported from oasis,
/// where it was Spoof Mode's). Any other key or click, or the field losing
/// focus, pauses it; the sidebar's typing row (ClipboardTypingRow) resumes
/// it where it stopped, or ends it.
@MainActor
final class ClipboardTyping: ObservableObject {
    static let shared = ClipboardTyping()

    enum State: Equatable { case idle, typing, paused }
    @Published private(set) var state = State.idle
    /// The window the run types in: its sidebar shows the typing row.
    @Published private(set) var window: NSWindow?
    let progress = ClipboardTypingProgress()

    /// A run under way, typing or paused.
    var isTyping: Bool { state != .idle }
    var isPaused: Bool { state == .paused }

    private var task: Task<Void, Never>?
    private var eventMonitor: Any?
    private weak var typingWebView: WKWebView?
    private weak var responder: NSResponder?
    /// The tab typed in, to bring back to the front on Resume.
    private weak var typingTab: Tab?
    private var focusToken: String?
    private var characters: [Character] = []
    private var next = 0
    /// Tests type at a fixed speed; otherwise the setting, read as it goes.
    private var fixedSpeed: Double?

    /// Match the physical number row even on layouts where 9 requires Shift.
    static func oasisKey(_ event: NSEvent) -> Bool {
        guard event.type == .keyDown, ContentView.digits[event.keyCode] == 9,
              let key = KeyCombo(event: event) else { return false }
        return key == KeyCombo("9") || key == KeyCombo("9", control: true)
    }

    /// The number row still switches tabs or spaces outside a page editor.
    func takeNine(_ event: NSEvent, in browser: Browser, board: NSPasteboard = .general) -> Bool {
        guard Self.oasisKey(event), !ShortcutStore.shared.isChanged("edit.typeClipboard"),
              let window = event.window, window === browser.window, window.isKeyWindow,
              !browser.peekInFront, let tab = browser.active,
              let responder = window.firstResponder as? NSView,
              Self.inField(responder, of: tab) else { return false }
        if event.modifierFlags.contains(.control),
           ShortcutStore.shared.owner(of: KeyCombo("9", control: true), except: "edit.typeClipboard") != nil {
            return false
        }
        if !event.isARepeat { toggle(board: board) }
        return true
    }

    /// Whether the focus is in a page field of this tab, in either engine:
    /// WebKit's page, or Chromium's, whose text input view has an input
    /// context only while a field has the caret.
    static func inField(_ responder: NSView, of tab: Tab) -> Bool {
        if let page = tab.chromium {
            return responder.isDescendant(of: page.view) && responder is NSTextInputClient
                && responder.inputContext != nil
        }
        guard let web = tab.built, responder === web || responder.isDescendant(of: web) else { return false }
        return tab.typing || web.inputContext != nil
    }

    /// The tab whose page, WebKit's or Chromium's, holds this view.
    static func tab(holding view: NSView?, in window: NSWindow) -> Tab? {
        guard let view, let browser = Browsers.all.first(where: { $0.window === window }) else { return nil }
        return (browser.tabs + browser.parkedTabs).first { tab in
            if let page = tab.chromium, view === page.view || view.isDescendant(of: page.view) { return true }
            if let web = tab.built, view === web || view.isDescendant(of: web) { return true }
            return false
        }
    }

    /// The shortcut: a run under way, typing or paused, ends; otherwise the
    /// clipboard starts typing into the focused field.
    func toggle(board: NSPasteboard = .general) {
        if isTyping { stop(); return }
        guard let text = board.string(forType: .string),
              let window = NSApp.keyWindow else { return }
        start(text: text, in: window)
    }

    /// The run ends: what is left is not typed.
    func stop() {
        task?.cancel()
        task = nil
        removeMonitor()
        if let webView = typingWebView, let token = focusToken {
            // A completed/cancelled run must release its DOM and iframe references.
            webView.evaluateJavaScript("if (globalThis.__oasisClipboardTyping?.token === '\(token)') delete globalThis.__oasisClipboardTyping;",
                in: nil, in: .defaultClient) { _ in }
        }
        typingWebView = nil
        typingTab = nil
        responder = nil
        focusToken = nil
        characters = []
        next = 0
        fixedSpeed = nil
        progress.typed = 0
        progress.total = 0
        window = nil
        if state != .idle { state = .idle }
    }

    /// Interrupted: the rest waits, where the caret was, for resume().
    func pause() {
        guard state == .typing else { return }
        task?.cancel()
        task = nil
        removeMonitor()
        state = .paused
        // Where typing had got to, kept for resuming should the field lose focus.
        if let webView = typingWebView, let token = focusToken {
            webView.callAsyncJavaScript(Self.saveCaret, arguments: ["token": token], in: nil, in: .defaultClient) { _ in }
        }
    }

    /// Typing goes on from where it paused: the page and its field brought
    /// back, and the caret where typing had got to unless you put it
    /// elsewhere in the same field yourself. Stays paused if the field is gone.
    func resume() {
        guard state == .paused, let window, let token = focusToken else { return }
        // The tab it types in, in front again.
        if let tab = typingTab, let browser = Browsers.all.first(where: { $0.window === window }),
           browser.active !== tab, (browser.tabs + browser.parkedTabs).contains(where: { $0 === tab }) {
            browser.select(tab)
        }
        state = .typing
        task = Task { [weak self] in
            // A moment for a newly selected tab's page to be put in the window.
            try? await Task.sleep(nanoseconds: 50_000_000)
            guard let self, !Task.isCancelled, self.focusToken == token else { return }
            window.makeKeyAndOrderFront(nil)
            if let responder = self.responder, window.firstResponder !== responder { window.makeFirstResponder(responder) }
            if let webView = self.typingWebView {
                guard (try? await webView.callAsyncJavaScript(Self.restoreFocus, arguments: ["token": token],
                                                              in: nil, contentWorld: .defaultClient)) as? Bool == true,
                      !Task.isCancelled else {
                    self.interrupted(token)
                    return
                }
            }
            await self.type(token: token)
        }
        installMonitor()
    }

    func start(text: String, in window: NSWindow, speedMultiplier: Double? = nil) {
        stop()
        let text = Self.plainText(text)
        guard !text.isEmpty, let responder = window.firstResponder,
              responder is NSTextInputClient else { return }
        var view = responder as? NSView
        while let current = view, !(current is WKWebView) { view = current.superview }
        let webView = view as? WKWebView
        let token = UUID().uuidString
        fixedSpeed = speedMultiplier.map(ClipboardTypingSpeed.normalized)
        characters = Array(text)
        next = 0
        progress.total = characters.count
        progress.typed = 0
        self.window = window
        self.responder = responder
        typingTab = Self.tab(holding: responder as? NSView, in: window)
        typingWebView = webView
        focusToken = token
        state = .typing
        installMonitor()
        task = Task { [weak self, weak webView] in
            guard let self, !Task.isCancelled else { return }
            if let webView {
                guard let mode = (try? await webView.callAsyncJavaScript(Self.captureFocus,
                    arguments: ["token": token], in: nil, contentWorld: .defaultClient)) as? String,
                      !Task.isCancelled else {
                    if self.focusToken == token, !Task.isCancelled { self.stop() }
                    return
                }
                // OneNote can restore its own caret between native input events.
                // Commit the text together so the editor cannot reorder it.
                if mode == "oneNote" {
                    if window.isKeyWindow, window.firstResponder === responder,
                       let client = responder as? NSTextInputClient {
                        client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
                    }
                    if self.focusToken == token { self.stop() }
                    return
                }
            }
            await self.type(token: token)
        }
    }

    /// Types from `next` on; pauses at the first interruption, ends at the end.
    private func type(token: String) async {
        while next < characters.count {
            guard !Task.isCancelled, focusToken == token else { return }
            guard let window, window.isKeyWindow, let responder, window.firstResponder === responder,
                  let client = responder as? NSTextInputClient else { interrupted(token); return }
            if let webView = typingWebView {
                guard (try? await webView.callAsyncJavaScript(Self.checkFocus,
                    arguments: ["token": token], in: nil, contentWorld: .defaultClient)) as? Bool == true else {
                    interrupted(token)
                    return
                }
            } else if let view = responder as? NSView, view.inputContext == nil {
                // Chromium's view, the caret gone from its field.
                interrupted(token)
                return
            }
            guard !Task.isCancelled, focusToken == token, window.isKeyWindow, window.firstResponder === responder else {
                interrupted(token)
                return
            }
            let character = characters[next]
            // Use the native text input path, never the paste action or DOM value setters.
            client.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
            next += 1
            progress.typed = next
            let speed = fixedSpeed ?? ClipboardTypingSpeed.savedMultiplier()
            do { try await Task.sleep(nanoseconds: Self.delay(after: character, speed: speed)) } catch { return }
        }
        if focusToken == token { stop() }
    }

    /// The field lost focus or the window its key: paused, not ended.
    private func interrupted(_ token: String) {
        guard focusToken == token, !Task.isCancelled else { return }
        pause()
    }

    private func installMonitor() {
        removeMonitor()
        // Any manual typing or click pauses the rest. Let the shortcut reach
        // the menu action so it can end the run.
        let shortcut = ShortcutStore.shared.key(for: "edit.typeClipboard")
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            // The monitor may run before the window shortcut.
            // Let either 9 reach it so ending cannot immediately restart.
            if Self.oasisKey(event), !ShortcutStore.shared.isChanged("edit.typeClipboard") { return event }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let isShortcut = event.type == .keyDown && shortcut.map { combo in
                event.charactersIgnoringModifiers?.lowercased() == combo.key && flags.contains(.command) == combo.command &&
                    flags.contains(.shift) == combo.shift && flags.contains(.option) == combo.option && flags.contains(.control) == combo.control
            } == true
            if !isShortcut { self?.pause() }
            return event
        }
    }

    private func removeMonitor() {
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
    }

    static func plainText(_ text: String) -> String {
        var result = ""
        for character in text {
            if character == "\t" || character.unicodeScalars.allSatisfy({ CharacterSet.newlines.contains($0) }) {
                result.append(" ")
            } else {
                // Remove control characters, while preserving Unicode text and emoji.
                for scalar in character.unicodeScalars where scalar.value >= 0x20 &&
                    !(0x7F...0x9F).contains(scalar.value) {
                    result.unicodeScalars.append(scalar)
                }
            }
        }
        return result
    }

    private static func delay(after character: Character, speed: Double) -> UInt64 {
        let milliseconds: Int
        switch character {
        case ".", ",", "!", "?", ";", ":": milliseconds = .random(in: 90...180)
        case " ": milliseconds = .random(in: 50...110)
        default: milliseconds = .random(in: 30...75)
        }
        // Short occasional pauses break up a uniform rhythm without changing text.
        let pause = Int.random(in: 0..<24) == 0 ? Int.random(in: 50...120) : 0
        return ClipboardTypingSpeed.scaledDelay(milliseconds: milliseconds + pause, multiplier: speed)
    }

    private static let captureFocus = """
        const path = [];
        let d = document;
        while (d) {
          const element = d.activeElement;
          if (!element) return false;
          path.push({ document: d, element });
          if (element.tagName !== 'IFRAME' && element.tagName !== 'FRAME') break;
          try { d = element.contentDocument; } catch (_) { d = null; }
        }
        const target = path[path.length - 1].element;
        const editable = target.isContentEditable ||
          ((target.tagName === 'INPUT' || target.tagName === 'TEXTAREA') && !target.disabled && !target.readOnly);
        // Cross-origin frames still receive native text input, with click/key cancellation.
        if (!editable && target.tagName !== 'IFRAME' && target.tagName !== 'FRAME') return false;
        // Office may host the editor in a cross-origin frame inside SharePoint.
        const oneNote = url => {
          if (!url) return false;
          const { hostname, pathname } = new URL(url, document.baseURI);
          if (/(^|[.])onenote[.](com|live[.]com|officeapps[.]live[.]com)$/.test(hostname)) return true;
          return /(^|[.])(sharepoint[.]com|office[.]com|officeapps[.]live[.]com|microsoft365[.]com|cloud[.]microsoft|onedrive[.]live[.]com)$/.test(hostname)
            && (/onenote/i.test(pathname) || /\\bOneNote\\b/i.test(document.title));
        };
        globalThis.__oasisClipboardTyping = { token, path };
        return path.some(({ document: doc, element }) => oneNote(doc.URL) ||
          ((element.tagName === 'IFRAME' || element.tagName === 'FRAME') && oneNote(element.src)))
          ? "oneNote" : "typing";
        """

    /// The caret in the field as typing paused, kept with the run's focus path.
    private static let saveCaret = """
        const state = globalThis.__oasisClipboardTyping;
        if (state?.token !== token) return false;
        const { document: d, element } = state.path[state.path.length - 1];
        try {
          if (typeof element.selectionStart === 'number')
            state.caret = { start: element.selectionStart, end: element.selectionEnd };
          else {
            const selection = d.getSelection();
            state.caret = selection?.rangeCount ? { range: selection.getRangeAt(0).cloneRange() } : null;
          }
        } catch (_) { state.caret = null; }
        return true;
        """

    /// The field focused again, outermost frame first, and the caret put
    /// back where typing paused. Left alone if it still has focus: a click
    /// in the field itself chose where typing goes on.
    private static let restoreFocus = """
        const state = globalThis.__oasisClipboardTyping;
        if (state?.token !== token || !state.path.every(({ element }) => element.isConnected)) return false;
        const focused = () => state.path.every(({ document: d, element }) => d.activeElement === element);
        if (!focused()) {
          for (const { element } of state.path) { try { element.focus({ preventScroll: true }); } catch (_) {} }
          const { document: d, element } = state.path[state.path.length - 1];
          const caret = state.caret;
          try {
            if (caret && 'start' in caret && element.setSelectionRange) element.setSelectionRange(caret.start, caret.end);
            else if (caret?.range) { const s = d.getSelection(); s.removeAllRanges(); s.addRange(caret.range); }
          } catch (_) {}
        }
        return focused();
        """

    private static let checkFocus = """
        const state = globalThis.__oasisClipboardTyping;
        return state?.token === token && state.path.every(({ document: d, element }) =>
          element.isConnected && d.activeElement === element && !element.disabled && !element.readOnly);
        """
}
