import AppKit
import CefChromium
import CefKit
import CryptoKit
import Foundation

// [savannah] The extensions you installed, in Chromium too. Savannah's own
// extensions run in WebKit (Extensions.swift), so a Chromium tab had none.
//
// Chromium is given a copy of each, made from the Chrome Web Store's own
// package (fetched and checked as Crx fetches WebKit's, then unpacked):
// the extension as Chrome runs it, not WebKit's copy with its shims, under
// its own id (the package's key kept in its manifest), so a site or an app
// that talks to it by id still finds it. One loaded from a folder is copied
// from that folder. Each copy carries ChromiumExtensionScripts' shim, and
// the helper that says which of savannah's tabs is in front goes with them.
// Copies are made again when WebKit's copy changes version.
//
// What is ready is given to Chromium when it starts; one not ready yet is
// fetched then, and loaded at once into each profile Chromium has open.
// After that, the list saved (added, turned off or on, removed) is applied
// to Chromium as it runs; one Chromium was given at its start can't be
// uninstalled, so is off for the rest of the run and not given at the next.
@MainActor
enum ChromiumExtensions {
    /// One of installed.json's rows, the little read here before
    /// Extensions has loaded.
    struct Row: Decodable, Equatable {
        let id: String
        var version: String?
        var enabled: Bool
        var fromStore: Bool
        var source: String?
    }

    /// A Chrome Web Store id: 32 letters, a to p.
    nonisolated static func isStoreID(_ id: String) -> Bool {
        id.count == 32 && id.allSatisfy { ("a"..."p").contains($0) }
    }

    /// Where Extensions keeps WebKit's (Extensions.folder).
    static var folder: URL { Store.folder.appendingPathComponent("Extensions", isDirectory: true) }
    /// Where Chromium's copies are.
    static var copies: URL { Store.folder.appendingPathComponent("Chromium Extensions", isDirectory: true) }
    static func copy(_ id: String) -> URL { copies.appendingPathComponent(id, isDirectory: true) }
    static var bridgeFolder: URL { copies.appendingPathComponent("savannah-tabs", isDirectory: true) }
    /// A copy's stamp: the version it was made from, with the scripts'.
    static let stampName = ".savannah-copy"

    /// installed.json's rows, or none.
    static func rows(in folder: URL? = nil) -> [Row] {
        let folder = folder ?? Self.folder
        guard let data = try? Data(contentsOf: folder.appendingPathComponent("installed.json")) else { return [] }
        return (try? JSONDecoder().decode([Row].self, from: data)) ?? []
    }

    nonisolated static func stamp(_ row: Row) -> String {
        "\(row.version ?? "")|\(ChromiumExtensionScripts.version)"
    }

    static func isReady(_ row: Row) -> Bool {
        (try? String(contentsOf: copy(row.id).appendingPathComponent(stampName), encoding: .utf8)) == stamp(row)
    }

    /// The rows Chromium is to have.
    static func wanted(_ rows: [Row]) -> [Row] {
        rows.filter { $0.enabled && ($0.fromStore ? isStoreID($0.id) : $0.source != nil) }
    }

    /// What Chromium is given when it starts: the helper and each copy
    /// ready; nothing at all with no extensions.
    static func configured(_ rows: [Row]) -> [CefRuntime.Configuration.Extension] {
        let wanted = wanted(rows)
        guard !wanted.isEmpty else { return [] }
        writeBridge()
        return [.unpacked(at: bridgeFolder)] + wanted.filter(isReady).map { .unpacked(at: copy($0.id)) }
    }

    // MARK: Copies

    /// Makes the copies not ready yet, and loads each into the profiles
    /// Chromium has open as it is made.
    static func prepareMissing(_ rows: [Row]) async {
        for row in wanted(rows) where !isReady(row) {
            do {
                try await prepare(row)
                for profile in profiles { await load(copy(row.id), into: profile) }
                startedWith.insert(row.id)
            } catch {
                NSLog("Savannah couldn't make Chromium's copy of %@: %@", row.id, error.localizedDescription)
            }
        }
    }

    static func prepare(_ row: Row) async throws {
        let files = FileManager.default
        try files.createDirectory(at: copies, withIntermediateDirectories: true)
        let staging = copies.appendingPathComponent(".making-\(row.id)", isDirectory: true)
        try? files.removeItem(at: staging)
        var key: String?
        if row.fromStore {
            let crx = try await Crx.fetch(row.id)
            let zip = try Crx.verifiedZip(crx, id: row.id)
            try Crx.unpack(zip, into: staging)
            key = publicKey(crx, id: row.id)
        } else if let source = row.source {
            try files.copyItem(at: URL(fileURLWithPath: source, isDirectory: true), to: staging)
        }
        try fit(staging, key: key)
        try Data(stamp(row).utf8).write(to: staging.appendingPathComponent(stampName))
        try? files.removeItem(at: copy(row.id))
        try files.moveItem(at: staging, to: copy(row.id))
    }

    /// A package made ready for Chromium: its id kept, the store's
    /// verification files (which Chromium refuses in a folder) left out, and
    /// the shim first in its worker and in each of its pages.
    nonisolated static func fit(_ folder: URL, key: String?) throws {
        let files = FileManager.default
        try? files.removeItem(at: folder.appendingPathComponent("_metadata"))
        let manifestURL = folder.appendingPathComponent("manifest.json")
        guard var manifest = try JSONSerialization.jsonObject(with: Data(contentsOf: manifestURL)) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        if let key { manifest["key"] = key }
        // A button that acts on the page it's pressed on (activeTab) needs
        // that page granted on the press, which only Chrome's own toolbar
        // does: the copy may act on the pages its button is pressed on.
        let permissions = manifest["permissions"] as? [String] ?? []
        if permissions.contains("activeTab") {
            var hosts = manifest["host_permissions"] as? [String] ?? []
            if !hosts.contains("<all_urls>") { hosts.append("<all_urls>") }
            manifest["host_permissions"] = hosts
        }
        try Data(ChromiumExtensionScripts.shim.utf8).write(to: folder.appendingPathComponent("savannah-tabs.js"))
        if var background = manifest["background"] as? [String: Any], let worker = background["service_worker"] as? String {
            let path = "/" + worker.replacingOccurrences(of: #"^(\./|/)+"#, with: "", options: .regularExpression)
            let wrapper = (background["type"] as? String) == "module"
                ? "import \"/savannah-tabs.js\";\nimport \"\(path)\";\n"
                : "importScripts(\"/savannah-tabs.js\", \"\(path)\");\n"
            try Data(wrapper.utf8).write(to: folder.appendingPathComponent("savannah-worker.js"))
            background["service_worker"] = "savannah-worker.js"
            manifest["background"] = background
        }
        let data = try JSONSerialization.data(withJSONObject: manifest, options: [.prettyPrinted, .withoutEscapingSlashes])
        try data.write(to: manifestURL)
        let walker = files.enumerator(at: folder, includingPropertiesForKeys: nil)
        while let file = walker?.nextObject() as? URL {
            guard ["html", "htm"].contains(file.pathExtension.lowercased()),
                  let page = try? String(contentsOf: file, encoding: .utf8) else { continue }
            try Data(withShim(page).utf8).write(to: file)
        }
    }

    /// A page with the shim's script first in it.
    nonisolated static func withShim(_ page: String) -> String {
        let tag = "<script src=\"/savannah-tabs.js\"></script>"
        guard !page.contains(tag) else { return page }
        if let head = page.range(of: #"<head[^>]*>"#, options: [.regularExpression, .caseInsensitive]) {
            return page.replacingCharacters(in: head, with: page[head] + tag)
        }
        if let html = page.range(of: #"<html[^>]*>"#, options: [.regularExpression, .caseInsensitive]) {
            return page.replacingCharacters(in: html, with: page[html] + tag)
        }
        return tag + page
    }

    /// The package's public key, base64, as a manifest's "key": the one
    /// whose hash is the id (Crx has checked its signature).
    nonisolated static func publicKey(_ crx: Data, id: String) -> String? {
        let bytes = [UInt8](crx)
        guard bytes.count > 12, Array(bytes[0..<4]) == Array("Cr24".utf8) else { return nil }
        let size = Int(UInt32(bytes[8]) | UInt32(bytes[9]) << 8 | UInt32(bytes[10]) << 16 | UInt32(bytes[11]) << 24)
        guard 12 + size <= bytes.count else { return nil }
        for (field, proof) in fields(Array(bytes[12..<(12 + size)])) where field == 2 || field == 3 {
            guard let key = fields(proof).first(where: { $0.0 == 1 })?.1 else { continue }
            if letters(Array(SHA256.hash(data: Data(key)).prefix(16))) == id { return Data(key).base64EncodedString() }
        }
        return nil
    }

    nonisolated static func letters(_ bytes: [UInt8]) -> String {
        String(bytes.flatMap { [Character(UnicodeScalar(97 + Int($0 >> 4))!), Character(UnicodeScalar(97 + Int($0 & 15))!)] })
    }

    /// A protobuf message's length-delimited fields.
    private nonisolated static func fields(_ b: [UInt8]) -> [(Int, [UInt8])] {
        var out: [(Int, [UInt8])] = []
        var i = 0
        func varint() -> Int? {
            var value = 0, shift = 0
            while i < b.count, shift < 64 {
                let byte = b[i]; i += 1
                value |= Int(byte & 0x7f) << shift
                if byte & 0x80 == 0 { return value }
                shift += 7
            }
            return nil
        }
        while i < b.count {
            guard let tag = varint() else { break }
            switch tag & 7 {
            case 0: _ = varint()
            case 2:
                guard let length = varint(), length >= 0, i + length <= b.count else { return out }
                out.append((tag >> 3, Array(b[i..<(i + length)])))
                i += length
            case 5: i += 4
            case 1: i += 8
            default: return out
            }
        }
        return out
    }

    /// The helper, written where Chromium loads it from.
    static func writeBridge() {
        let files = FileManager.default
        try? files.createDirectory(at: bridgeFolder, withIntermediateDirectories: true)
        let parts = [
            ("manifest.json", ChromiumExtensionScripts.bridgeManifest), ("cs.js", ChromiumExtensionScripts.bridgeContent),
            ("bg.js", ChromiumExtensionScripts.bridgeWorker), ("host.html", ChromiumExtensionScripts.bridgeHost),
            ("host.js", ChromiumExtensionScripts.bridgeHostScript),
        ]
        for (name, text) in parts {
            let file = bridgeFolder.appendingPathComponent(name)
            if (try? String(contentsOf: file, encoding: .utf8)) != text { try? Data(text.utf8).write(to: file) }
        }
    }

    // MARK: Profiles

    /// The profiles a Chromium tab has used this run.
    private(set) static var profiles: [CefProfile] = []
    private static var hosts: [ObjectIdentifier: BridgeHost] = [:]

    /// A Chromium tab's profile, seen: its helper host is made, so what the
    /// helper says reaches savannah.
    static func saw(_ profile: CefProfile) {
        guard !profiles.contains(where: { $0 === profile }) else { return }
        profiles.append(profile)
        guard started else { return }
        hosts[ObjectIdentifier(profile)] = BridgeHost(profile: profile)
        // Copies made since Chromium started, which it wasn't given.
        let late = wanted(rows()).filter { isReady($0) && !startedWith.contains($0.id) }
        guard !late.isEmpty else { return }
        Task { @MainActor in for row in late { await load(copy(row.id), into: profile) } }
    }

    /// Whether Chromium has the helper (given at its start, or loaded once
    /// the first extension came), and which copies it has.
    private(set) static var started = false
    private(set) static var startedWith: Set<String> = []
    /// Whether Chromium is running at all.
    private static var running = false
    /// The copies Chromium was given at its start.
    private static var givenAtStart: Set<String> = []
    /// Copies turned off in Chromium this run.
    private static var turnedOff: Set<String> = []

    /// Chromium's start: what it is given, and the copies not ready made.
    static func start(_ configuration: inout CefRuntime.Configuration) {
        running = true
        let rows = rows()
        configuration.extensions = configured(rows)
        started = !configuration.extensions.isEmpty
        startedWith = Set(wanted(rows).filter(isReady).map(\.id))
        givenAtStart = startedWith
        guard started else { return }
        Task { @MainActor in await prepareMissing(rows) }
    }

    /// The list of extensions saved (Extensions.save): what was added,
    /// turned on or off, or removed reaches Chromium now, not at its next
    /// start. Changes arriving while one is applied are applied after it.
    static func changed() {
        guard running else { return }
        if syncing { again = true; return }
        syncing = true
        Task { @MainActor in
            repeat { again = false; await sync() } while again
            syncing = false
        }
    }
    private static var syncing = false
    private static var again = false

    static func sync() async {
        let rows = rows()
        let wanted = wanted(rows)
        let wantedIDs = Set(wanted.map(\.id))
        // The first extension of a run that started with none: the helper first.
        if !started, !wanted.isEmpty {
            writeBridge()
            started = true
            for profile in profiles {
                await load(bridgeFolder, into: profile)
                hosts[ObjectIdentifier(profile)] = BridgeHost(profile: profile)
            }
        }
        // Turned back on.
        for id in turnedOff.intersection(wantedIDs) {
            for profile in profiles { try? await profile.extensions.setEnabled(true, for: CefExtension.ID(id)) }
            turnedOff.remove(id)
        }
        // Turned off, or removed.
        let installedIDs = Set(rows.map(\.id))
        for id in startedWith.subtracting(wantedIDs) {
            let removed = !installedIDs.contains(id)
            for profile in profiles {
                let ext = CefExtension.ID(id)
                // One Chromium was given at its start can't be uninstalled
                // (it came on the command line): off for the rest of the run,
                // and not given at the next.
                if removed, !givenAtStart.contains(id), (try? await profile.extensions.uninstall(ext)) != nil { continue }
                try? await profile.extensions.setEnabled(false, for: ext)
            }
            if removed {
                startedWith.remove(id)
                turnedOff.remove(id)
                try? FileManager.default.removeItem(at: copy(id))
            } else {
                turnedOff.insert(id)
            }
        }
        // Turned on, with a copy made before: loaded into each profile.
        for row in wanted where isReady(row) && !startedWith.contains(row.id) {
            for profile in profiles { await load(copy(row.id), into: profile) }
            startedWith.insert(row.id)
        }
        // Added, or a new version: made, and loaded into each profile.
        await prepareMissing(rows)
    }

    static func load(_ folder: URL, into profile: CefProfile) async {
        do {
            if try await !profile.extensions.isDeveloperModeEnabled() {
                try await profile.extensions.setDeveloperModeEnabled(true)
            }
            _ = try await profile.extensions.loadUnpacked(at: folder)
        } catch {
            NSLog("Savannah couldn't load %@ into Chromium: %@", folder.lastPathComponent, error.localizedDescription)
        }
    }

    // MARK: The button

    /// Its manifest, when Chromium has a copy of the extension.
    static func manifest(_ id: String) -> [String: Any]? {
        guard let data = try? Data(contentsOf: copy(id).appendingPathComponent("manifest.json")) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    /// An extension's button pressed over a Chromium tab: its popup, its
    /// side panel, or its own click listeners, as Chrome's toolbar would.
    /// False when the tab in front isn't Chromium's, or Chromium has no
    /// copy of it: WebKit's then.
    static func press(_ id: String, in browser: Browser, from anchor: NSView?) -> Bool {
        guard let host = browser.active?.chromium, let manifest = manifest(id),
              let bridge = hosts[ObjectIdentifier(host.page.profile)] else { return false }
        let action = (manifest["action"] ?? manifest["browser_action"]) as? [String: Any]
        let popup = (action?["default_popup"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        Task { @MainActor in
            await bridge.focus(host.page.url)
            if let popup, let url = URL(string: "chrome-extension://\(id)/\(popup.trimmingPrefix("/"))") {
                ChromiumExtensionPopup(url: url, for: host).show(in: browser, from: anchor)
                return
            }
            let answer = await bridge.click(id)
            let declared = (manifest["side_panel"] as? [String: Any])?["default_path"] as? String
            let path = (answer?["panel"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? declared
            if (answer?["listeners"] as? Int ?? 0) == 0, answer?["panelOnClick"] as? Bool == true || declared != nil, let path {
                openPanel(id, path: path, over: host, in: browser)
            }
        }
        return true
    }

    /// The helper's hidden page for a tab's profile (the bench asks it).
    static func hostPage(for host: ChromiumPage) -> CefPage? {
        hosts[ObjectIdentifier(host.page.profile)]?.page
    }

    /// An extension's side panel over the tab, on the window's right.
    static func openPanel(_ id: String, path: String, over host: ChromiumPage, in browser: Browser) {
        guard let url = URL(string: "chrome-extension://\(id)/\(path.trimmingPrefix("/"))") else { return }
        let height = max(420, (browser.window?.contentView?.bounds.height ?? 700) - 80)
        ChromiumExtensionPopup(url: url, for: host, fixed: NSSize(width: 400, height: height)).show(in: browser, from: nil)
    }

    /// A side panel the extension opened itself, in the window in front.
    static func panelAsked(_ id: String, path: String, profile: CefProfile) {
        guard let browser = Browsers.front, let host = browser.active?.chromium, host.page.profile === profile,
              let manifest = manifest(id) else { return }
        let declared = (manifest["side_panel"] as? [String: Any])?["default_path"] as? String
        guard let path = path.isEmpty ? declared : path else { return }
        openPanel(id, path: path, over: host, in: browser)
    }
}

/// The helper's hidden page in one profile: savannah asks the helper
/// through it, and what the helper says comes back through its bridge.
@MainActor
final class BridgeHost: NSObject, CefPageDelegate {
    let page: CefPage
    let view: CefWindowedPageView
    weak var profile: CefProfile?

    private struct Said: Decodable { let kind: String; let id: String?; let path: String? }

    init(profile: CefProfile) {
        self.profile = profile
        var configuration = CefPage.Configuration()
        configuration.profile = profile
        let bridge = CefBridge(name: "savannahHost")
        configuration.bridges.append(bridge)
        page = CefPage(url: URL(string: "chrome-extension://\(ChromiumExtensionScripts.bridgeID)/host.html")!, configuration: configuration)
        view = CefWindowedPageView(page: page)
        super.init()
        page.delegate = self
        view.frame = ChromiumPage.closingWindow.contentLayoutRect
        ChromiumPage.closingWindow.contentView?.addSubview(view)
        bridge.handle("post") { [weak self] (said: Said) in
            guard let profile = self?.profile, said.kind == "panel", let id = said.id else { return }
            ChromiumExtensions.panelAsked(id, path: said.path ?? "", profile: profile)
        }
    }

    func focus(_ url: URL?) async {
        guard let url else { return }
        _ = try? await page.evaluateJavaScript("window.savannahTabs.focus(\(Self.quoted(url.absoluteString)))")
    }

    func click(_ id: String) async -> [String: Any]? {
        guard let text = try? await page.evaluateJavaScript(
            "window.savannahTabs.click(\(Self.quoted(id))).then(r => JSON.stringify(r || {}))") as? String,
              let data = text.data(using: .utf8) else { return nil }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    nonisolated static func quoted(_ text: String) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: [text])) ?? Data("[\"\"]".utf8)
        return String(String(decoding: data, as: UTF8.self).dropFirst().dropLast())
    }
}
