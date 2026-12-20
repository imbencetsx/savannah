import AppKit
import CryptoKit
import Foundation
import os
import Security

// [savannah] Updates from savannah's own GitHub releases, through Search's
// updater (Updater.swift): its checks at launch and every hour, its menu
// item, its retries and its swap of the bundle in place. Only where the
// release comes from and how it is trusted are savannah's.
//
// savannah is signed ad hoc, with no Developer ID: a signature that only
// says the bundle is whole, not who made it. What says who made it is a
// small file, savannah-update.json, signed with an Ed25519 key kept in the
// Keychain of the Mac that makes the releases (`./savannah.sh release-key`)
// and checked here against the public half below. The file names the disk
// image for each chip with its SHA-256; nothing is installed that doesn't
// match it. `./savannah.sh release` makes all three files and the release.
//
// A release on GitHub:
//   savannah-update.json      {"app": "savannah", "repo": …, "version": …,
//                              "build": …, "minimumSystemVersion": …,
//                              "notes": …, "files": {"arm64": {"name": …,
//                              "sha256": …, "size": …}}}
//   savannah-update.json.sig  the Ed25519 signature of those exact bytes
//   Savannah-<version>-<arch>.dmg
enum SavannahUpdates {
    nonisolated static let log = Logger(subsystem: "com.officecommun.search", category: "savannah-update")
    /// Why the last install was refused, for the bench and the log.
    nonisolated(unsafe) static var lastRefusal = ""
    nonisolated static let repo = "imbencetsx/savannah"
    nonisolated static let manifestName = "savannah-update.json"
    nonisolated static let signatureName = "savannah-update.json.sig"
    /// The public half of the release key (raw Ed25519, base64).
    nonisolated static let publicKey = "Aav1VnaYrOFsBxRRAsQTCejo9gtoE4a2fRGCMzQG7K4="

    /// On in the app build.sh makes (Info.plist's SavannahUpdates). A test
    /// run reads only a feed it is handed (testFeed), never GitHub: once a
    /// release was out, every probe would have swapped build/'s app for it.
    nonisolated static var on: Bool {
        if Store.testing { return testFeed != nil }
        // A second savannah (SavannahCopy) never: the update is the main app.
        if SavannahCopy.name != nil { return false }
        return Bundle.main.infoDictionary?["SavannahUpdates"] as? Bool == true
    }

    nonisolated static var arch: String {
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }

    /// Built for a release (`./build.sh release dmg`, Info.plist's
    /// SavannahReleaseBuild): it never takes a test feed or key, whatever
    /// the environment it is started with says.
    nonisolated static var releaseBuild: Bool {
        Bundle.main.infoDictionary?["SavannahReleaseBuild"] as? Bool == true
    }

    /// A test run's own releases and key: a local copy of the API's answer
    /// and the key its files were signed with. Never the browser people use,
    /// and never a build that was made for a release.
    nonisolated static var testFeed: URL? {
        guard Store.testing, !releaseBuild, let set = ProcessInfo.processInfo.environment["SAVANNAH_RELEASES"] else { return nil }
        return URL(string: set)
    }

    nonisolated static var key: String {
        if testFeed != nil, let set = ProcessInfo.processInfo.environment["SAVANNAH_UPDATE_KEY"] { return set }
        return publicKey
    }

    nonisolated static var latest: URL {
        testFeed ?? URL(string: "https://api.github.com/repos/\(repo)/releases/latest")!
    }

    enum Refused: Error, Equatable {
        case signature, manifest, download, hash, mount, noApp, wrongApp, notNewer, unsigned, busy
    }

    // MARK: The release

    struct Manifest: Equatable {
        let version: String
        let build: Int
        let name: String
        let sha256: String
        let size: Int64
        let notes: String?
        let minimumSystemVersion: String?
    }

    /// The manifest, if `signature` is the release key's over exactly these
    /// bytes and it is savannah's, for this repository and this chip.
    nonisolated static func manifest(_ data: Data, signature: Data, key: String, arch: String) throws -> Manifest {
        guard let raw = Data(base64Encoded: key), let publicKey = try? Curve25519.Signing.PublicKey(rawRepresentation: raw),
              publicKey.isValidSignature(signature, for: data)
        else { throw Refused.signature }
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              json["app"] as? String == "savannah", json["repo"] as? String == repo,
              let version = json["version"] as? String, !version.isEmpty,
              let build = (json["build"] as? NSNumber)?.intValue, build > 0,
              let file = (json["files"] as? [String: Any])?[arch] as? [String: Any],
              let name = file["name"] as? String, name.hasSuffix(".dmg"), !name.contains("/"),
              let sha = (file["sha256"] as? String)?.lowercased(), sha.count == 64,
              sha.allSatisfy({ $0.isHexDigit }),
              let size = (file["size"] as? NSNumber)?.int64Value, size > 0, size < 2 << 30
        else { throw Refused.manifest }
        let notes = (json["notes"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        return Manifest(version: version, build: build, name: name, sha256: sha, size: size,
                        notes: notes.flatMap { $0.isEmpty ? nil : $0 },
                        minimumSystemVersion: json["minimumSystemVersion"] as? String)
    }

    /// The newest release, as Updater.fetch reads Search's feed: nil when
    /// there is none, it can't be read, or it doesn't check out.
    static func fetch() async -> Updater.Release? {
        guard let data = await get(latest, limit: 1 << 20),
              let release = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              release["draft"] as? Bool != true, release["prerelease"] as? Bool != true,
              let assets = release["assets"] as? [[String: Any]]
        else { return nil }
        func asset(_ name: String) -> (url: URL, size: Int64)? {
            guard let found = assets.first(where: { $0["name"] as? String == name }),
                  let link = (found["browser_download_url"] as? String).flatMap(URL.init(string:)),
                  allowed(link)
            else { return nil }
            return (link, (found["size"] as? NSNumber)?.int64Value ?? 0)
        }
        guard let manifestAsset = asset(manifestName), let signatureAsset = asset(signatureName),
              let manifestData = await get(manifestAsset.url, limit: 64 << 10),
              let signature = await get(signatureAsset.url, limit: 1 << 10),
              let manifest = try? manifest(manifestData, signature: signature, key: key, arch: arch),
              let disk = asset(manifest.name), disk.size == manifest.size
        else { return nil }
        var found = Updater.Release(version: manifest.version, build: manifest.build, archive: disk.url, dmg: disk.url,
                                    sha256: manifest.sha256, notes: manifest.notes,
                                    minimumSystemVersion: manifest.minimumSystemVersion)
        found.dmgSha256 = manifest.sha256
        found.dmgSize = manifest.size
        return found
    }

    /// GitHub's own addresses, over https; a test run's local server too.
    nonisolated static func allowed(_ url: URL) -> Bool {
        if testFeed != nil, url.scheme == "http", url.host == "127.0.0.1" { return true }
        guard url.scheme?.lowercased() == "https", let host = url.host?.lowercased() else { return false }
        return host == "github.com" || host == "api.github.com"
    }

    private static func get(_ url: URL, limit: Int) async -> Data? {
        var request = URLRequest(url: url)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("savannah-updater", forHTTPHeaderField: "User-Agent")
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("savannah-get-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: file) }
        guard (try? await transfer(request, to: file, limit: Int64(limit))) != nil else { return nil }
        return try? Data(contentsOf: file)
    }

    /// One transfer, written to `file` as it arrives and stopped the moment
    /// it passes `limit` bytes, or when it is told to be, or ends up, any
    /// size but `exact`: a server can't fill the memory or the disk before
    /// anything is checked. Only a 2xx answer is kept.
    nonisolated static func transfer(_ request: URLRequest, to file: URL, limit: Int64, exact: Int64? = nil) async throws {
        guard FileManager.default.createFile(atPath: file.path, contents: nil) else { throw Refused.download }
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        let capped = Capped(limit: limit, exact: exact, handle: handle)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = request.timeoutInterval
        ProxyNetwork.stamp(configuration)
        let session = URLSession(configuration: configuration, delegate: capped, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            capped.continuation = continuation
            session.dataTask(with: request).resume()
        }
    }

    /// Transfer's delegate. Its calls come one at a time, on the session's
    /// own serial queue.
    nonisolated private final class Capped: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        let limit: Int64
        let exact: Int64?
        let handle: FileHandle
        var count: Int64 = 0
        var failure: Error?
        var continuation: CheckedContinuation<Void, Error>?

        init(limit: Int64, exact: Int64?, handle: FileHandle) {
            self.limit = exact.map { min($0, limit) } ?? limit
            self.exact = exact
            self.handle = handle
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
            let told = response.expectedContentLength
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                  told <= limit, exact.map({ told < 0 || told == $0 }) ?? true
            else {
                failure = Refused.download
                return completionHandler(.cancel)
            }
            completionHandler(.allow)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            guard failure == nil else { return }
            count += Int64(data.count)
            guard count <= limit else {
                failure = Refused.download
                return dataTask.cancel()
            }
            do { try handle.write(contentsOf: data) } catch {
                failure = error
                dataTask.cancel()
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            var result = failure ?? error
            if result == nil, let exact, count != exact { result = Refused.download }
            let continuation = self.continuation
            self.continuation = nil
            if let result { continuation?.resume(throwing: result) } else { continuation?.resume() }
        }
    }

    // MARK: The disk image

    /// The disk image, fetched into `folder` and checked against the
    /// signed manifest's hash.
    static func disk(_ release: Updater.Release, into folder: URL) async throws -> URL {
        guard let expected = release.dmgSha256 ?? release.sha256, let size = release.dmgSize else { throw Refused.hash }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let dmg = folder.appendingPathComponent("Savannah \(release.version).dmg")
        var request = URLRequest(url: release.dmg)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 120
        request.setValue("savannah-updater", forHTTPHeaderField: "User-Agent")
        try? FileManager.default.removeItem(at: dmg)
        do { try await transfer(request, to: dmg, limit: size, exact: size) } catch {
            try? FileManager.default.removeItem(at: dmg)
            throw Refused.download
        }
        guard try digest(of: dmg) == expected else {
            try? FileManager.default.removeItem(at: dmg)
            throw Refused.hash
        }
        return dmg
    }

    /// The app in the release's disk image, copied out into `folder` and
    /// checked: this app, the build the manifest names and newer than this
    /// one, its signature whole. The image is let go of whatever happens.
    static func unpack(_ release: Updater.Release, into folder: URL) async throws -> URL {
        do {
            let fresh = try await unpacked(release, into: folder)
            log.notice("update \(release.build, privacy: .public): checked, swapping in")
            return fresh
        } catch {
            refused(release, error)
            throw error
        }
    }

    nonisolated static func refused(_ release: Updater.Release, _ error: Error) {
        lastRefusal = String(describing: error) + (lastRefusal.hasPrefix("saw:") ? " " + lastRefusal : "")
        log.error("update \(release.build, privacy: .public) refused: \(lastRefusal, privacy: .public)")
    }

    private static func unpacked(_ release: Updater.Release, into folder: URL) async throws -> URL {
        let dmg = try await disk(release, into: folder)
        // Mounted in the temporary folder itself, not in `folder`: a disk
        // mounted inside TemporaryItems (where the swap's scratch is) can't
        // be read, "Operation not permitted".
        let mount = FileManager.default.temporaryDirectory
            .appendingPathComponent("savannah-mount-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        // Let go of before the attach is even tried: one that fails part
        // way can still leave the image attached.
        defer {
            if isMountPoint(mount), !run("/usr/bin/hdiutil", ["detach", mount.path, "-force"]) {
                log.error("update: couldn't detach \(mount.path, privacy: .public)")
            }
            try? FileManager.default.removeItem(at: mount)
        }
        guard run("/usr/bin/hdiutil", ["attach", dmg.path, "-nobrowse", "-readonly", "-noautoopen",
                                       "-mountpoint", mount.path]) else { throw Refused.mount }
        let keys: [URLResourceKey] = [.isSymbolicLinkKey, .isDirectoryKey]
        let apps = (try? FileManager.default.contentsOfDirectory(at: mount, includingPropertiesForKeys: keys)) ?? []
        if Store.testing { lastRefusal = "saw: " + apps.map { "\($0.lastPathComponent)=\(identifier(of: $0) ?? "-")" }.joined(separator: ",") + " want \(Bundle.main.bundleIdentifier ?? "-")" }
        // A real folder on the image itself: never a link out of it, which
        // the plist read and ditto would both follow.
        guard let inside = apps.first(where: {
            let values = try? $0.resourceValues(forKeys: Set(keys))
            return $0.pathExtension == "app" && values?.isSymbolicLink == false && values?.isDirectory == true
                && identifier(of: $0) == Bundle.main.bundleIdentifier
        })
        else { throw Refused.noApp }
        let fresh = folder.appendingPathComponent("fresh", isDirectory: true).appendingPathComponent(inside.lastPathComponent)
        try FileManager.default.createDirectory(at: fresh.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard run("/usr/bin/ditto", [inside.path, fresh.path]) else { throw Refused.noApp }
        try verify(fresh, build: release.build, over: Updater.build)
        return fresh
    }

    /// This app, exactly the build named, newer than `current`, and sealed:
    /// every file the signature covers as it was signed.
    nonisolated static func verify(_ bundle: URL, build: Int, over current: Int) throws {
        let plist = bundle.appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              info["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier
        else { throw Refused.wrongApp }
        let built = Int(info["CFBundleVersion"] as? String ?? "") ?? 0
        guard built == build, built > current else { throw Refused.notNewer }
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(bundle as CFURL, [], &code) == errSecSuccess, let code else {
            throw Refused.unsigned
        }
        let strict = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures | kSecCSCheckNestedCode)
        guard SecStaticCodeCheckValidity(code, strict, nil) == errSecSuccess else { throw Refused.unsigned }
    }

    /// Something is mounted at `folder`: it is on another device than the
    /// folder it is in.
    nonisolated static func isMountPoint(_ folder: URL) -> Bool {
        var here = stat(), above = stat()
        guard stat(folder.path, &here) == 0, stat(folder.deletingLastPathComponent().path, &above) == 0 else { return false }
        return here.st_dev != above.st_dev
    }

    /// The build of the app at `bundle` on disk, 0 if it can't be read.
    nonisolated static func build(of bundle: URL) -> Int {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return 0 }
        return Int(info["CFBundleVersion"] as? String ?? "") ?? 0
    }

    /// `body` with nobody else installing: one install at a time across
    /// every savannah this account runs, and, under that, never over a
    /// build at `target` as new as the one coming, so a copy that has run
    /// for days can't put back an older release over one another copy just
    /// installed.
    nonisolated static func exclusively(_ release: Updater.Release, over target: URL, _ body: () throws -> Void) throws {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("savannah-update.lock").path
        let lock = open(path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard lock >= 0 else { throw Refused.busy }
        defer { close(lock) }
        guard flock(lock, LOCK_EX | LOCK_NB) == 0 else { throw Refused.busy }
        defer { flock(lock, LOCK_UN) }
        guard release.build > build(of: target) else { throw Refused.notNewer }
        try body()
    }

    nonisolated static func identifier(of bundle: URL) -> String? {
        guard let data = try? Data(contentsOf: bundle.appendingPathComponent("Contents/Info.plist")),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return info["CFBundleIdentifier"] as? String
    }

    nonisolated static func digest(of file: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var sha = SHA256()
        while let chunk = try handle.read(upToCount: 1 << 20), !chunk.isEmpty { sha.update(data: chunk) }
        return sha.finalize().map { String(format: "%02x", $0) }.joined()
    }

    @discardableResult
    nonisolated private static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do { try process.run() } catch { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }
}

extension Updater {
    /// The name the updater's lines say.
    nonisolated static var appName: String { SavannahUpdates.on ? "savannah" : "Search" }
}
