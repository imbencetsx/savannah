import CryptoKit
import JavaScriptCore
import XCTest
@testable import Search

@MainActor
final class ChromiumExtensionsTests: XCTestCase {
    private func parses(_ source: String, file: StaticString = #filePath, line: UInt = #line) {
        let context = JSContext()!
        var exception: JSValue?
        context.exceptionHandler = { _, value in exception = value }
        // Checked as a function's body, so nothing in it runs.
        context.evaluateScript("new Function(\(BridgeHost.quoted(source)))")
        XCTAssertNil(exception, exception?.toString() ?? "", file: file, line: line)
    }

    func testScriptsParse() {
        parses(ChromiumExtensionScripts.shim)
        parses(ChromiumExtensionScripts.bridgeWorker)
        parses(ChromiumExtensionScripts.bridgeContent)
        parses(ChromiumExtensionScripts.bridgeHostScript)
        XCTAssertNotNil(try JSONSerialization.jsonObject(with: Data(ChromiumExtensionScripts.bridgeManifest.utf8)))
    }

    func testShimNamesTheHelper() {
        XCTAssertTrue(ChromiumExtensionScripts.shim.contains("'\(ChromiumExtensionScripts.bridgeID)'"))
    }

    func testBridgeKeyIsItsID() throws {
        let key = try XCTUnwrap(Data(base64Encoded: ChromiumExtensionScripts.bridgeKey))
        let hash = [UInt8](SHA256.hash(data: key).prefix(16))
        XCTAssertEqual(ChromiumExtensions.letters(hash), ChromiumExtensionScripts.bridgeID)
    }

    func testShimGoesFirstInAPage() {
        let tag = "<script src=\"/savannah-tabs.js\"></script>"
        XCTAssertEqual(ChromiumExtensions.withShim("<html><head><title>x</title></head></html>"),
                       "<html><head>\(tag)<title>x</title></head></html>")
        XCTAssertEqual(ChromiumExtensions.withShim("<HEAD lang=en><b>"), "<HEAD lang=en>\(tag)<b>")
        XCTAssertEqual(ChromiumExtensions.withShim("<div>"), tag + "<div>")
        let once = ChromiumExtensions.withShim("<head>")
        XCTAssertEqual(ChromiumExtensions.withShim(once), once)
    }

    func testFitKeepsTheIDAndWrapsTheWorker() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("fit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("_metadata"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let manifest: [String: Any] = ["manifest_version": 3, "name": "T", "version": "1",
                                       "permissions": ["activeTab", "scripting"],
                                       "background": ["service_worker": "./bg/worker.js", "type": "module"]]
        try JSONSerialization.data(withJSONObject: manifest).write(to: folder.appendingPathComponent("manifest.json"))
        try Data("<html><head></head></html>".utf8).write(to: folder.appendingPathComponent("popup.html"))
        try ChromiumExtensions.fit(folder, key: "KEY")
        let fitted = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("manifest.json"))) as? [String: Any])
        XCTAssertEqual(fitted["key"] as? String, "KEY")
        XCTAssertEqual((fitted["background"] as? [String: Any])?["service_worker"] as? String, "savannah-worker.js")
        XCTAssertEqual(fitted["host_permissions"] as? [String], ["<all_urls>"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("_metadata").path))
        let wrapper = try String(contentsOf: folder.appendingPathComponent("savannah-worker.js"), encoding: .utf8)
        XCTAssertEqual(wrapper, "import \"/savannah-tabs.js\";\nimport \"/bg/worker.js\";\n")
        XCTAssertTrue(try String(contentsOf: folder.appendingPathComponent("popup.html"), encoding: .utf8).contains("savannah-tabs.js"))
    }

    func testOnlyWhatChromiumCanHave() {
        let rows = [
            ChromiumExtensions.Row(id: String(repeating: "a", count: 32), version: "1", enabled: true, fromStore: true),
            ChromiumExtensions.Row(id: String(repeating: "b", count: 32), version: "1", enabled: false, fromStore: true),
            ChromiumExtensions.Row(id: "local-x", version: "1", enabled: true, fromStore: false),
            ChromiumExtensions.Row(id: "local-y", version: "1", enabled: true, fromStore: false, source: "/tmp/y"),
        ]
        XCTAssertEqual(ChromiumExtensions.wanted(rows).map(\.id), [String(repeating: "a", count: 32), "local-y"])
    }
}
