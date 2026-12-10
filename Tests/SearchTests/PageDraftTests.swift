import WebKit
import XCTest
@testable import Search

@MainActor
final class PageDraftTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    func testEmbeddedDraftsKeepTabAwakeUntilClearedOrRemoved() async throws {
        _ = NSApplication.shared
        let browser = Browser(record: WindowRecord())
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()
        let tab = Tab(configuration: configuration)
        defer { tab.close(); browser.closeAll() }
        let web = tab.web
        let url = try XCTUnwrap(URL(string: "https://draft.example/"))
        tab.setAddressOptimistically(url)
        web.loadHTMLString("<title>Drafts</title><textarea></textarea>", baseURL: url)
        let deadline = Date().addingTimeInterval(5)
        while (web.title != "Drafts" || web.isLoading) && Date() < deadline {
            try await Task.sleep(for: .milliseconds(20))
        }
        let made = try await web.callAsyncJavaScript("""
            const child = `
              <form><textarea></textarea></form><script>
              const box = document.querySelector('textarea, input'); // [savannah] verify search fields too
              onmessage = e => {
                if (e.data === 'edit') {
                  box.focus();
                  document.execCommand('insertText', false, 'draft');
                } else if (e.data === 'delete') { // [savannah] begin: a prefilled search field erased by an edit
                  box.focus();
                  box.select();
                  document.execCommand('delete');
                } else { document.forms[0].reset(); } // [savannah] end
                parent.postMessage(Boolean(box.value), '*');
              };
              </script>`;
            for (const sandbox of ['', 'allow-scripts']) {
              const frame = document.createElement('iframe');
              if (sandbox) frame.setAttribute('sandbox', sandbox);
              frame.srcdoc = sandbox ? child.replace('<textarea></textarea>', '<input type="search" value="saved">') : child; // [savannah]
              await new Promise(ok => { frame.onload = ok; document.body.append(frame); });
            }
            window.ask = (i, command) => new Promise(ok => {
              window.addEventListener('message', e => ok([e.origin, e.data]), {once:true});
              frames[i].postMessage(command, '*');
            });
            return frames.length;
            """, in: nil, contentWorld: .page)
        XCTAssertEqual(made as? Int, 2)

        func edit(_ frame: Int, _ command: String) async throws -> [Any] {
            let result = try await web.callAsyncJavaScript("return await ask(i, command);",
                arguments: ["i": frame, "command": command], in: nil, contentWorld: .page)
            return try XCTUnwrap(result as? [Any])
        }
        func unsaved() async -> Bool {
            await withCheckedContinuation { c in tab.unsaved { c.resume(returning: $0) } }
        }

        // [savannah] begin: WebKit sanitises values whose authored default is empty or invalid
        let effective = try await web.callAsyncJavaScript("""
            const fields = new Set();
            \(PageDraftFields.script)
            return [
              ['range', {min: '10', max: '90', step: '5'}, '65'],
              ['color', {}, '#448866'],
              ['number', {value: 'invalid'}, '34']
            ].flatMap(([type, attributes, changed]) => {
              const input = document.createElement('input');
              input.type = type;
              for (const [name, value] of Object.entries(attributes)) input.setAttribute(name, value);
              const initial = input.value;
              input.value = changed;
              const didEdit = edited(input);
              input.value = initial;
              return [didEdit, edited(input)];
            });
            """, in: nil, contentWorld: .page)
        XCTAssertEqual(effective as? [Bool], [true, false, true, false, true, false])
        // [savannah] end

        let clean = await unsaved()
        XCTAssertFalse(clean)
        let same = try await edit(0, "edit")
        XCTAssertEqual(same.last as? Bool, true)
        let cross = try await edit(1, "edit")
        XCTAssertEqual(cross.first as? String, "null", "The sandboxed sibling has an opaque origin")
        XCTAssertEqual(cross.last as? Bool, true)
        _ = try await edit(0, "reset")
        let reason = await withCheckedContinuation { c in browser.sleep(tab) { c.resume(returning: $0) } }
        XCTAssertEqual(reason, "holding something typed")
        XCTAssertNotNil(tab.built)
        _ = try await edit(1, "reset")
        let cleared = await unsaved()
        XCTAssertFalse(cleared)
        let deleted = try await edit(1, "delete") // [savannah] begin: an empty edited value is still a draft
        XCTAssertEqual(deleted.last as? Bool, false)
        let erased = await unsaved()
        XCTAssertTrue(erased)
        _ = try await edit(1, "reset") // [savannah] end
        _ = try await edit(1, "edit")
        let again = await unsaved()
        XCTAssertTrue(again)
        _ = try await web.evaluateJavaScript("document.querySelectorAll('iframe')[1].remove()")
        let afterRemoval = await unsaved()
        XCTAssertFalse(afterRemoval)
        _ = try await web.evaluateJavaScript("sessionStorage.setItem('step', 'review')", contentWorld: .page)
        let afterDraft = await withCheckedContinuation { c in browser.sleep(tab) { c.resume(returning: $0) } }
        XCTAssertEqual(afterDraft, "asleep")
        XCTAssertNil(tab.built)
        XCTAssertTrue(try XCTUnwrap(KeptSession.script(for: tab)).contains("review"))
    }
}
