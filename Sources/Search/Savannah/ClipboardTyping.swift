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

/// Types the clipboard into the focused field one character at a time,
/// through the native text input path, on a page Spoof Mode is on for
/// (ported from oasis). Any key or click stops it.
@MainActor
final class ClipboardTyping: ObservableObject {
    static let shared = ClipboardTyping()
    @Published private(set) var isTyping = false
    private var task: Task<Void, Never>?
    private var eventMonitor: Any?
    private weak var typingWebView: WKWebView?
    private var focusToken: String?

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
              !browser.peekInFront, browser.spoofed, let tab = browser.active,
              let web = tab.built, let responder = window.firstResponder as? NSView,
              responder === web || responder.isDescendant(of: web),
              tab.typing || web.inputContext != nil else { return false }
        if event.modifierFlags.contains(.control),
           ShortcutStore.shared.owner(of: KeyCombo("9", control: true), except: "edit.typeClipboard") != nil {
            return false
        }
        if !event.isARepeat { toggle(spoofModeEnabled: true, board: board) }
        return true
    }

    func toggle(spoofModeEnabled: Bool, board: NSPasteboard = .general) {
        if isTyping { stop(); return }
        guard spoofModeEnabled,
              let text = board.string(forType: .string),
              let window = NSApp.keyWindow else { return }
        start(text: text, in: window, spoofModeEnabled: spoofModeEnabled)
    }

    func stop() {
        task?.cancel()
        task = nil
        isTyping = false
        if let eventMonitor { NSEvent.removeMonitor(eventMonitor) }
        eventMonitor = nil
        if let webView = typingWebView, let token = focusToken {
            // A completed/cancelled run must release its DOM and iframe references.
            webView.evaluateJavaScript("if (globalThis.__oasisClipboardTyping?.token === '\(token)') delete globalThis.__oasisClipboardTyping;",
                in: nil, in: .defaultClient) { _ in }
        }
        typingWebView = nil
        focusToken = nil
    }

    func start(text: String, in window: NSWindow, spoofModeEnabled: Bool, speedMultiplier: Double? = nil) {
        stop()
        let text = Self.plainText(text)
        guard spoofModeEnabled, !text.isEmpty, let responder = window.firstResponder,
              responder is NSTextInputClient else { return }
        var view = responder as? NSView
        while let current = view, !(current is WKWebView) { view = current.superview }
        let webView = view as? WKWebView
        let token = UUID().uuidString
        let speed = ClipboardTypingSpeed.normalized(speedMultiplier ?? ClipboardTypingSpeed.savedMultiplier())
        isTyping = true
        typingWebView = webView
        focusToken = token
        // Any manual typing or click cancels the remaining text. Let the
        // shortcut reach the menu action so it can stop an active run.
        let shortcut = ShortcutStore.shared.key(for: "edit.typeClipboard")
        eventMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .leftMouseDown, .rightMouseDown, .otherMouseDown]) { [weak self] event in
            // The cancellation monitor may run before the window shortcut.
            // Let either 9 reach it so a stop cannot immediately restart.
            if Self.oasisKey(event), !ShortcutStore.shared.isChanged("edit.typeClipboard") { return event }
            let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let isShortcut = event.type == .keyDown && shortcut.map { combo in
                event.charactersIgnoringModifiers?.lowercased() == combo.key && flags.contains(.command) == combo.command &&
                    flags.contains(.shift) == combo.shift && flags.contains(.option) == combo.option && flags.contains(.control) == combo.control
            } == true
            if !isShortcut { self?.stop() }
            return event
        }
        task = Task { [weak self, weak window, weak responder, weak webView] in
            defer {
                // A cancelled run must not stop a newer run.
                if !Task.isCancelled { self?.stop() }
            }
            guard !Task.isCancelled else { return }
            if let webView {
                guard let mode = (try? await webView.callAsyncJavaScript(Self.captureFocus,
                    arguments: ["token": token], in: nil, contentWorld: .defaultClient)) as? String else { return }
                // OneNote can restore its own caret between native input events.
                // Commit the text together so the editor cannot reorder it.
                if mode == "oneNote" {
                    guard !Task.isCancelled, let window, window.isKeyWindow,
                          window.firstResponder === responder, let client = responder as? NSTextInputClient else { return }
                    client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
                    return
                }
            }
            // Iterate grapheme clusters so emoji and combining marks stay intact.
            for character in text {
                guard !Task.isCancelled, let window, window.isKeyWindow,
                      window.firstResponder === responder,
                      let client = responder as? NSTextInputClient else { return }
                if let webView {
                    guard (try? await webView.callAsyncJavaScript(Self.checkFocus,
                        arguments: ["token": token], in: nil, contentWorld: .defaultClient)) as? Bool == true else { return }
                }
                guard !Task.isCancelled, window.isKeyWindow, window.firstResponder === responder else { return }
                // Use the native text input path, never the paste action or DOM value setters.
                client.insertText(String(character), replacementRange: NSRange(location: NSNotFound, length: 0))
                do { try await Task.sleep(nanoseconds: Self.delay(after: character, speed: speed)) } catch { return }
            }
        }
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

    private static let checkFocus = """
        const state = globalThis.__oasisClipboardTyping;
        return state?.token === token && state.path.every(({ document: d, element }) =>
          element.isConnected && d.activeElement === element && !element.disabled && !element.readOnly);
        """
}
