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

    func testNineOnlyInSpoofedPageEditor() throws {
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
        XCTAssertFalse(typing.takeNine(nine, in: browser, board: board))
        let site = SpoofSite(host: "typing.example.invalid", includeSubdomains: false)
        SpoofStore.shared.add(site)
        defer { SpoofStore.shared.remove(site) }
        typing.start(text: "sample", in: window, spoofModeEnabled: true)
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
        typing.start(text: sample, in: window, spoofModeEnabled: true, speedMultiplier: 10)
        for _ in 0..<200 where typing.isTyping { try await Task.sleep(nanoseconds: 10_000_000) }
        let result = try await web.evaluateJavaScript("document.getElementById('editor').textContent")
        XCTAssertEqual(result as? String, sample)
        let edits = try await web.evaluateJavaScript("window.edits")
        XCTAssertEqual(edits as? Int, singleInsert ? 1 : sample.count)
    }
}
