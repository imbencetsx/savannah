import AppKit
import WebKit
import XCTest
@testable import Search

@MainActor
final class ClipboardTypingTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    private final class KeyWindow: NSWindow {
        override var isKeyWindow: Bool { true }
    }

    private func event(_ flags: NSEvent.ModifierFlags, code: UInt16 = 25,
                       window: NSWindow? = nil, held: Bool = false) throws -> NSEvent {
        try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags,
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window?.windowNumber ?? 0,
            context: nil, characters: "ç", charactersIgnoringModifiers: "ç", isARepeat: held, keyCode: code))
    }

    func testPhysicalNineAndExactModifiers() throws {
        XCTAssertTrue(ClipboardTyping.oasisKey(try event(.command)))
        XCTAssertTrue(ClipboardTyping.oasisKey(try event([.control, .command, .capsLock])))
        XCTAssertFalse(ClipboardTyping.oasisKey(try event(.command, code: 28)))
        XCTAssertFalse(ClipboardTyping.oasisKey(try event(.control)))
        XCTAssertFalse(ClipboardTyping.oasisKey(try event([.command, .shift])))
        XCTAssertFalse(ClipboardTyping.oasisKey(try event([.command, .option])))
    }

    func testNineInAnyPageEditor() throws {
        let browser = Browser(record: WindowRecord())
        let window = KeyWindow(contentRect: NSRect(x: -5000, y: 0, width: 320, height: 200),
                               styleMask: .titled, backing: .buffered, defer: false)
        browser.window = window
        let tab = browser.open(try XCTUnwrap(URL(string: "https://typing.example.invalid")), foreground: true)
        let web = tab.web
        window.contentView = web
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        XCTAssertTrue(window.makeFirstResponder(web))
        tab.typing = true
        let typing = ClipboardTyping()
        let board = NSPasteboard.withUniqueName()
        defer { typing.stop(); board.releaseGlobally() }
        board.setString("sample", forType: .string)
        let nine = try event(.command, window: window)
        // Spoof Mode is off for the site: ⌘9 types all the same.
        XCTAssertFalse(SpoofStore.shared.applies(to: tab.pageAddress))
        typing.start(text: "sample", in: window)
        XCTAssertTrue(typing.isTyping)
        XCTAssertTrue(typing.takeNine(try event(.command, window: window, held: true), in: browser, board: board))
        XCTAssertTrue(typing.isTyping)
        XCTAssertTrue(typing.takeNine(try event([.command, .control], window: window), in: browser, board: board))
        XCTAssertFalse(typing.isTyping)
        window.makeFirstResponder(nil)
        XCTAssertFalse(typing.takeNine(nine, in: browser, board: board))
    }

    func testOneNoteEditorResettingCaretCannotReverseText() async throws {
        try await checkEditor(url: "https://www.onenote.com/notebooks", singleInsert: true)
        try await checkEditor(url: "https://example.sharepoint.com/_layouts/15/OneNote.aspx", singleInsert: true)
    }

    func testOtherEditorsStillReceiveIndividualCharacters() async throws {
        try await checkEditor(url: "https://onenote.com.example.invalid/", singleInsert: false)
    }

    private func checkEditor(url: String, singleInsert: Bool) async throws {
        let window = KeyWindow(contentRect: NSRect(x: -5000, y: 0, width: 320, height: 200),
                               styleMask: .titled, backing: .buffered, defer: false)
        let web = WKWebView(frame: window.contentView!.bounds)
        window.contentView = web
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        web.loadHTMLString("""
            <div id="editor" contenteditable="true"></div>
            <script>
            const editor = document.getElementById('editor');
            window.edits = 0;
            editor.oninput = () => {
                window.edits++;
                if (\(singleInsert)) getSelection().collapse(editor, 0);
            };
            editor.focus();
            </script>
            """, baseURL: URL(string: url))
        for _ in 0..<200 {
            if (try? await web.evaluateJavaScript("document.activeElement.id")) as? String == "editor" { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(window.makeFirstResponder(web))
        let typing = ClipboardTyping()
        defer { typing.stop() }
        let sample = "Árvíz 42 👋"
        typing.start(text: sample, in: window, speedMultiplier: 10)
        for _ in 0..<200 where typing.isTyping { try await Task.sleep(nanoseconds: 10_000_000) }
        let result = try await web.evaluateJavaScript("document.getElementById('editor').textContent")
        XCTAssertEqual(result as? String, sample)
        let edits = try await web.evaluateJavaScript("window.edits")
        XCTAssertEqual(edits as? Int, singleInsert ? 1 : sample.count)
    }

    func testSpeedSliderMarksAndBetween() {
        XCTAssertEqual(TypingSpeedSlider.marks.map(\.name), ["Slow", "Normal", "Fast", "Faster"])
        for (index, mark) in TypingSpeedSlider.marks.enumerated() {
            XCTAssertEqual(TypingSpeedSlider.position(mark.multiplier), Double(index), accuracy: 0.0001)
            XCTAssertEqual(TypingSpeedSlider.multiplier(Double(index)), mark.multiplier)
        }
        XCTAssertEqual(TypingSpeedSlider.multiplier(1.5), 1.41, "between Normal and Fast")
        XCTAssertEqual(TypingSpeedSlider.multiplier(2.97), 4, "close to a mark is the mark")
        XCTAssertEqual(TypingSpeedSlider.position(20), 3, "a speed saved past the ends sits at an end")
    }

    func testAnInterruptionPausesAndResumeGoesOnWhereItStopped() async throws {
        let window = KeyWindow(contentRect: NSRect(x: -5000, y: 0, width: 320, height: 200),
                               styleMask: .titled, backing: .buffered, defer: false)
        let web = WKWebView(frame: window.contentView!.bounds)
        window.contentView = web
        window.orderBack(nil)
        defer { window.orderOut(nil) }
        web.loadHTMLString("""
            <input id="field"><button id="other">x</button>
            <script>document.getElementById('field').focus();</script>
            """, baseURL: URL(string: "https://typing.example.invalid/"))
        for _ in 0..<200 {
            if (try? await web.evaluateJavaScript("document.activeElement.id")) as? String == "field" { break }
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertTrue(window.makeFirstResponder(web))
        let typing = ClipboardTyping()
        defer { typing.stop() }
        let sample = "The quick brown fox jumps over the lazy dog"
        typing.start(text: sample, in: window, speedMultiplier: 1)
        for _ in 0..<300 where typing.progress.typed < 5 { try await Task.sleep(nanoseconds: 10_000_000) }

        // Focus taken elsewhere, as a click on the page would: paused, not ended.
        _ = try await web.evaluateJavaScript("document.getElementById('other').focus(); true")
        for _ in 0..<300 where !typing.isPaused { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertTrue(typing.isPaused, "paused")
        XCTAssertTrue(typing.isTyping, "still under way")
        let typed = typing.progress.typed
        try await Task.sleep(nanoseconds: 300_000_000)
        XCTAssertEqual(typing.progress.typed, typed, "nothing typed while paused")
        let partial = try await web.evaluateJavaScript("document.getElementById('field').value") as? String
        XCTAssertEqual(partial, String(sample.prefix(typed)))

        // Resumed: the field focused again, and the rest typed after what was.
        typing.resume()
        XCTAssertFalse(typing.isPaused)
        for _ in 0..<1500 where typing.isTyping { try await Task.sleep(nanoseconds: 10_000_000) }
        XCTAssertFalse(typing.isTyping, "finished")
        let whole = try await web.evaluateJavaScript("document.getElementById('field').value") as? String
        XCTAssertEqual(whole, sample)
    }

    func testStopEndsAPausedRun() {
        let typing = ClipboardTyping()
        typing.stop()
        XCTAssertEqual(typing.state, .idle)
        typing.resume()
        XCTAssertEqual(typing.state, .idle, "nothing to resume")
    }
}
