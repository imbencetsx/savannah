import CefKit
import XCTest
@testable import Search

/// What the savannah command may reach (SavannahGrant, SavannahControl,
/// SavannahLook) and who answers a page's dialog (AgentDialog).
@MainActor
final class AgentAccessTests: XCTestCase {
    override class func setUp() {
        TestWorld.enter()
        super.setUp()
    }

    private func refused(_ work: () async throws -> Any, _ code: String, file: StaticString = #filePath, line: UInt = #line) async {
        do {
            _ = try await work()
            XCTFail("not refused", file: file, line: line)
        } catch let failure as SavannahControl.Failure {
            XCTAssertEqual(failure.code, code, file: file, line: line)
        } catch { XCTFail("\(error)", file: file, line: line) }
    }

    func testAGrantIsItsClientsAlone() {
        let browser = Browser()
        let grant = SavannahGrant("Codex", browser, seesTabs: false)
        XCTAssertNil(SavannahGrant.find(nil, client: "Codex", space: nil))
        XCTAssertNil(SavannahGrant.find("guess", client: "Codex", space: nil))
        XCTAssertNil(SavannahGrant.find(grant.token, client: "Claude Code", space: nil), "another client's")
        XCTAssertNil(SavannahGrant.find(grant.token, client: "Codex", space: UUID()), "another space's")
        grant.revoke()
        XCTAssertNil(SavannahGrant.find(grant.token, client: "Codex", space: nil), "gone with Stop")
    }

    func testWithoutTheBoxOnlyItsOwnTabs() async throws {
        let browser = Browser()
        let mine = browser.open(URL(string: "about:blank#one")!, foreground: false)
        let yours = browser.open(URL(string: "about:blank#two")!, foreground: false)
        let count = browser.tabs.count
        let grant = SavannahGrant("Codex", browser, seesTabs: false)
        grant.owned = [mine.id]
        let control = SavannahControl(browser: browser, grant: grant)
        let windows = try await control.answer("windows", [:]) as? [[String: Any]]
        XCTAssertEqual((windows?.first?["tabs"] as? [Any])?.count, 1)
        for method in ["history", "pinned", "settings", "set", "run", "subscribe"] {
            await refused({ try await control.answer(method, [:]) }, "refused")
        }
        await refused({ try await control.answer("quit", [:]) }, "unknown_method")
        let closed = try await control.answer("apply", ["ops": [["op": "tab.close", "tabs": [yours.id.uuidString]]]]) as? [String: Any]
        XCTAssertNotNil(closed)
        XCTAssertEqual(browser.tabs.count, count, "your tab stays")
    }

    func testTheLookAloneCanBeSet() {
        let prefs = Preferences()
        for key in ["agents", "bench", "savannah.chromium", "blocking", "home"] {
            XCTAssertNotNil(SavannahLook.set(key, true, prefs), key)
        }
        XCTAssertNotNil(SavannahLook.set("look", "pink", prefs))
        XCTAssertNotNil(SavannahLook.set("sidebar.width", 9999.0, prefs))
    }

    func testCommandsKeepHistoryAndTheAgentsOwnStop() {
        let ids = Command.all.filter { SavannahControl.runs($0) }.map(\.id)
        XCTAssertTrue(ids.contains("file.newTab"))
        for id in ["file.stopAgent", "history.clear", "history.clearData"] { XCTAssertFalse(ids.contains(id), id) }
    }

    func testAnUnseenDialogWaitsForTheAgent() async {
        let tab = UUID()
        async let given = AgentDialog.ask(tab, in: nil, visible: false) { _ in
            XCTFail("a sheet over your window"); return .dismiss
        }
        let took = await AgentDialog.reply(tab, accept: true, text: "Ada")
        XCTAssertTrue(took)
        let answer = await given
        XCTAssertEqual(answer, .accept(text: "Ada"))
        let none = await AgentDialog.reply(tab, accept: true, text: nil)
        XCTAssertFalse(none, "none is left")
    }

    func testAnUnseenDialogGoesWithTheAgent() async {
        let tab = UUID()
        async let given = AgentDialog.ask(tab, in: nil, visible: false) { _ in .accept(text: "") }
        await Task.yield()
        try? await Task.sleep(for: .milliseconds(30))
        AgentDialog.abandon(tab)
        let answer = await given
        XCTAssertEqual(answer, .dismiss)
    }
}
