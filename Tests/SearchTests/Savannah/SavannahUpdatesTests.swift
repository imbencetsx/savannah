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
}
