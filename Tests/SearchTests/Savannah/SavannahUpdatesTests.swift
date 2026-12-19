import CryptoKit
import XCTest
@testable import Search

/// savannah's update file is read only when the release key signed those
/// exact bytes, and only for savannah, its repository and this chip.
final class SavannahUpdatesTests: XCTestCase {
    private let key = Curve25519.Signing.PrivateKey()
    private var publicKey: String { key.publicKey.rawRepresentation.base64EncodedString() }
    private let sha = String(repeating: "ab", count: 32)

    private func manifest(_ edit: (inout [String: Any]) -> Void = { _ in }) -> Data {
        var json: [String: Any] = [
            "app": "savannah", "repo": SavannahUpdates.repo, "version": "1.0.30", "build": 202612200101,
            "minimumSystemVersion": "14.0", "notes": "Quicker",
            "files": ["arm64": ["name": "Savannah-1.0.30-arm64.dmg", "sha256": sha, "size": 1234]],
        ]
        edit(&json)
        return try! JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
    }

    private func read(_ data: Data, signedBy signer: Curve25519.Signing.PrivateKey? = nil, arch: String = "arm64") throws
        -> SavannahUpdates.Manifest {
        let signature = try (signer ?? key).signature(for: data)
        return try SavannahUpdates.manifest(data, signature: signature, key: publicKey, arch: arch)
    }

    func testASignedFileIsRead() throws {
        let read = try read(manifest())
        XCTAssertEqual(read.version, "1.0.30")
        XCTAssertEqual(read.build, 202612200101)
        XCTAssertEqual(read.name, "Savannah-1.0.30-arm64.dmg")
        XCTAssertEqual(read.sha256, sha)
        XCTAssertEqual(read.size, 1234)
        XCTAssertEqual(read.notes, "Quicker")
    }

    func testAnotherKeysSignatureIsRefused() {
        XCTAssertThrowsError(try read(manifest(), signedBy: Curve25519.Signing.PrivateKey())) {
            XCTAssertEqual($0 as? SavannahUpdates.Refused, .signature)
        }
    }

    func testABytesChangeAfterSigningIsRefused() throws {
        let data = manifest()
        let signature = try key.signature(for: data)
        var changed = data
        changed[changed.count - 2] ^= 1
        XCTAssertThrowsError(try SavannahUpdates.manifest(changed, signature: signature, key: publicKey, arch: "arm64"))
    }

    func testOnlySavannahsOwnForThisChip() {
        XCTAssertThrowsError(try read(manifest { $0["app"] = "search" }))
        XCTAssertThrowsError(try read(manifest { $0["repo"] = "someone/else" }))
        XCTAssertThrowsError(try read(manifest(), arch: "x86_64"), "no Intel build in it")
        XCTAssertThrowsError(try read(manifest { $0["files"] = ["arm64": ["name": "../evil.dmg", "sha256": self.sha, "size": 1]] }))
        XCTAssertThrowsError(try read(manifest { $0["files"] = ["arm64": ["name": "a.dmg", "sha256": "short", "size": 1]] }))
        XCTAssertThrowsError(try read(manifest { $0["build"] = 0 }))
    }

    func testOnlyGitHubOverHTTPS() {
        XCTAssertTrue(SavannahUpdates.allowed(URL(string: "https://github.com/imbencetsx/savannah/releases/download/v1/a.dmg")!))
        XCTAssertFalse(SavannahUpdates.allowed(URL(string: "http://github.com/a.dmg")!))
        XCTAssertFalse(SavannahUpdates.allowed(URL(string: "https://example.com/a.dmg")!))
        XCTAssertFalse(SavannahUpdates.allowed(URL(string: "https://github.com.evil.example/a.dmg")!))
    }

    func testTheReleaseKeyIsSet() {
        XCTAssertNotNil(Data(base64Encoded: SavannahUpdates.publicKey).flatMap {
            try? Curve25519.Signing.PublicKey(rawRepresentation: $0)
        }, "./savannah.sh release-key puts it in")
    }

    func testAnUnsignedOrOlderBundleIsRefused() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("savannah-verify-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = folder.appendingPathComponent("Fake.app/Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        let info: [String: Any] = ["CFBundleIdentifier": Bundle.main.bundleIdentifier ?? "x", "CFBundleVersion": "20"]
        try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Info.plist"))
        let bundle = folder.appendingPathComponent("Fake.app")
        XCTAssertThrowsError(try SavannahUpdates.verify(bundle, build: 20, over: 30)) {
            XCTAssertEqual($0 as? SavannahUpdates.Refused, .notNewer)
        }
        XCTAssertThrowsError(try SavannahUpdates.verify(bundle, build: 21, over: 10)) {
            XCTAssertEqual($0 as? SavannahUpdates.Refused, .notNewer, "not the build the file names")
        }
        XCTAssertThrowsError(try SavannahUpdates.verify(bundle, build: 20, over: 10)) {
            XCTAssertEqual($0 as? SavannahUpdates.Refused, .unsigned)
        }
    }

    func testNothingGoesInOverABuildAsNewOnDisk() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("savannah-lock-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let app = folder.appendingPathComponent("Fake.app/Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: app, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleVersion": "50"], format: .xml, options: 0)
            .write(to: app.appendingPathComponent("Info.plist"))
        let target = folder.appendingPathComponent("Fake.app")
        func release(_ build: Int) -> Updater.Release {
            Updater.Release(version: "1", build: build, archive: target, dmg: target, sha256: nil, notes: nil,
                            minimumSystemVersion: nil)
        }
        var ran = false
        XCTAssertThrowsError(try SavannahUpdates.exclusively(release(50), over: target) { ran = true }) {
            XCTAssertEqual($0 as? SavannahUpdates.Refused, .notNewer)
        }
        XCTAssertFalse(ran, "another copy already put this build in")
        try SavannahUpdates.exclusively(release(51), over: target) { ran = true }
        XCTAssertTrue(ran)
    }

    func testATransferStopsAtItsLimitAndWantsItsExactSize() async throws {
        // The stand-in server is only taken in a test world.
        let had = getenv("SEARCH_PROBE").map { String(cString: $0) }
        setenv("SEARCH_PROBE", had ?? "1", 1)
        ProxyNetwork.testProtocols = [Serve.self]
        defer {
            ProxyNetwork.testProtocols = []
            if had == nil { unsetenv("SEARCH_PROBE") }
        }
        XCTAssertFalse(ProxyNetwork.testProtocols.isEmpty)
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("savannah-transfer-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: file) }
        func get(_ bytes: Int, said: Int?, limit: Int64, exact: Int64? = nil) async -> Bool {
            var request = URLRequest(url: URL(string: "https://savannah.test/\(bytes)/\(said ?? -1)")!)
            request.timeoutInterval = 5
            return (try? await SavannahUpdates.transfer(request, to: file, limit: limit, exact: exact)) != nil
        }
        let fits = await get(100, said: 100, limit: 100)
        XCTAssertTrue(fits)
        XCTAssertEqual(try Data(contentsOf: file).count, 100)
        let saidTooMuch = await get(100, said: 100, limit: 99)
        XCTAssertFalse(saidTooMuch, "refused on what the answer says it holds")
        let sentTooMuch = await get(300_000, said: nil, limit: 1000)
        XCTAssertFalse(sentTooMuch, "stopped as it passes the limit, with no length given")
        XCTAssertLessThan((try? Data(contentsOf: file).count) ?? 0, 1001, "nothing past the limit kept")
        let short = await get(100, said: nil, limit: 1000, exact: 200)
        XCTAssertFalse(short, "a disk image must be the size its signed file gives")
        let exact = await get(200, said: 200, limit: 1000, exact: 200)
        XCTAssertTrue(exact)
    }

    func testOnlyATestBuildTakesATestFeed() {
        XCTAssertFalse(SavannahUpdates.releaseBuild, "the test runner isn't a release build")
        XCTAssertNil(SavannahUpdates.testFeed, "no feed handed to this run")
    }
}

/// https://savannah.test/<bytes>/<length said, -1 for none>: that many
/// bytes, in 64 KB pieces.
private final class Serve: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { request.url?.host == "savannah.test" }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let parts = request.url!.pathComponents
        let bytes = Int(parts[1])!, said = Int(parts[2])!
        var headers: [String: String] = [:]
        if said >= 0 { headers["Content-Length"] = String(said) }
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        var sent = 0
        while sent < bytes {
            let piece = min(65536, bytes - sent)
            client?.urlProtocol(self, didLoad: Data(repeating: 7, count: piece))
            sent += piece
        }
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
