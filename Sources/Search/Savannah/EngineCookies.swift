import AppKit
import CefKit
import CryptoKit
import Foundation
import WebKit

// Sign-ins the same in WebKit and Chromium, both ways, all the time
// (savannah). Each WebKit store (the default one, a space's own) and the
// Chromium profile its tabs use are a pair: from the first Chromium page in
// it, the two are compared every few seconds while savannah is in front,
// once more as it goes to the back, and before a tab changes engine, and
// what changed on one side is made on the other: a sign-in, a cookie
// renewed, a sign-out (a cookie gone). So a tab that moves to WebKit (its
// video, Spoof Mode, Open Copy in WebKit) is still signed in, and so is
// WebKit when Chromium is turned off again.
//
// Only a value actually observed in both jars can later be signed out.
// Keep salted fingerprints across launches so switching back after using
// WebKit alone can distinguish a rotated sign-in from Chromium's stale one.
// Never infer a deletion from a missing session cookie during startup.
//
// Compared by name, domain and path. Renewals can change just the expiry.
// Polled, because WebKit announces no change in a store made by identifier
// (SessionCookies.swift) and Chromium announces none at all.

@MainActor
final class EngineCookies {
    /// How often a pair is compared while savannah is in front.
    static let every: TimeInterval = 4

    private static var pairs: [String: EngineCookies] = [:]
    private static var watching = false

    static func key(_ store: WKWebsiteDataStore) -> String {
        store.identifier?.uuidString ?? (store.isPersistent ? "default" : "private")
    }

    /// The pair for `store`, made with its first Chromium page.
    @discardableResult
    static func pair(_ store: WKWebsiteDataStore, _ profile: CefProfile) -> EngineCookies? {
        guard store.isPersistent else { return nil }
        let key = key(store)
        if let pair = pairs[key] { return pair }
        let pair = EngineCookies(store: store, profile: profile)
        pairs[key] = pair
        watch()
        return pair
    }

    static func syncNow(_ store: WKWebsiteDataStore) async {
        await pairs[key(store)]?.sync()
    }

    static func canNavigate(_ store: WKWebsiteDataStore) -> Bool {
        guard let pair = pairs[key(store)] else { return false }
        return pair.active && !pair.opening && !Store.settings.bool(forKey: clearKey(key(store)))
    }

    /// Wait for WebKit's restore before reading either jar.
    static func beforeWebKitLoad(in store: WKWebsiteDataStore, _ go: @escaping @MainActor () -> Void) {
        SharedSignIns.beforeLoad(in: store) {
            guard let pair = pairs[key(store)] else { return go() }
            Task {
                await pair.sync()
                go()
            }
        }
    }

    static func webKitOpened(_ store: WKWebsiteDataStore) {
        guard store.isPersistent, !SavannahEngine.running else { return }
        Store.settings.set(true, forKey: "savannah.cookies.webKitOnly." + key(store))
    }

    static func syncAll() {
        guard !Browsers.quitting else { return }
        for pair in pairs.values where pair.running == nil { Task { await pair.sync() } }
    }

    /// CefApplication shuts Chromium down before the AppKit quit delegate.
    /// Start while both engines still run, even if a poll is in flight.
    static func leavingChromium() {
        guard SavannahEngine.running else { return }
        for pair in pairs.values { Task { await pair.sync() } }
    }

    static func quit() {
        guard SavannahEngine.running, !pairs.isEmpty else { return NSApp.terminate(nil) }
        var finished = false
        let finish: @MainActor () -> Void = {
            guard !finished else { return }
            finished = true
            NSApp.terminate(nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + SessionCookies.quitLimit) { finish() }
        Task {
            for pair in Array(pairs.values) where !finished { await pair.sync() }
            finish()
        }
    }

    /// Sign out even when Chromium is off or this profile has no open tabs.
    /// The marker survives a shutdown or failed delete until a flush succeeds.
    static func clear(_ store: WKWebsiteDataStore, then done: @escaping @MainActor () -> Void) {
        guard store.isPersistent else { return done() }
        let id = key(store)
        Store.settings.set(true, forKey: clearKey(id))
        try? FileManager.default.removeItem(at: ledger(id))
        guard SavannahEngine.running else { return done() }
        let profile = store.identifier.map { CefProfile.persistent(id: $0.uuidString.lowercased()) } ?? .default
        guard let pair = pair(store, profile) else { return done() }
        pair.clearing += 1
        Task {
            await pair.running?.value
            pair.base = [:]
            pair.lifetimes = [:]
            try? FileManager.default.removeItem(at: ledger(id))
            await pair.clearChromiumIfNeeded()
            done()
        }
    }

    static func cleared(_ store: WKWebsiteDataStore) {
        guard let pair = pairs[key(store)], pair.clearing > 0 else { return }
        pair.clearing -= 1
    }

    private static func clearKey(_ id: String) -> String { "savannah.cookies.clear." + id }
    private static func ledger(_ id: String) -> URL { Store.file("engine-agreement-" + id + ".json") }

    private static func watch() {
        guard !watching else { return }
        watching = true
        Timer.scheduledTimer(withTimeInterval: every, repeats: true) { _ in
            MainActor.assumeIsolated {
                // A probe's hidden window is never in front.
                guard NSApp.isActive || Store.testing else { return }
                syncAll()
            }
        }
        NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { syncAll() }
        }
    }

    let store: WKWebsiteDataStore
    let profile: CefProfile
    /// Each cookie's value as both sides last had it, this launch.
    private(set) var base: [String: String] = [:]
    private var lifetimes: [String: Lifetime] = [:]
    private var running: Task<Void, Never>?
    private var queued: Task<Void, Never>?
    private var clearing = 0
    private var opening = true

    private init(store: WKWebsiteDataStore, profile: CefProfile) {
        self.store = store
        self.profile = profile
        SessionCookies.keep(store)
    }

    /// Concurrent navigations share a pass queued after any current read.
    func sync() async {
        if let queued { return await queued.value }
        let previous = running
        let next = Task { @MainActor in
            await previous?.value
            queued = nil
            await compare()
            if queued == nil { running = nil }
        }
        queued = next
        running = next
        await next.value
    }

    @discardableResult
    private func clearChromiumIfNeeded() async -> Bool {
        let marker = Self.clearKey(Self.key(store))
        guard Store.settings.bool(forKey: marker) else { return true }
        do {
            try await profile.deleteCookies()
            try await profile.flushCookies()
            Store.settings.removeObject(forKey: marker)
            return true
        } catch { return false }
    }

    private func webKitJar() async -> [String: HTTPCookie] {
        Dictionary((await store.httpCookieStore.allCookies()).compactMap { cookie in
            Self.usable(cookie).map { (Self.same(cookie.name, cookie.domain, cookie.path), $0) }
        }, uniquingKeysWith: { a, _ in a })
    }

    private func chromiumJar() async throws -> [String: CefProfile.Cookie] {
        Dictionary((try await profile.cookies()).compactMap { cookie in
            Self.usable(cookie).map { (Self.same(cookie.name, cookie.domain, cookie.path), $0) }
        }, uniquingKeysWith: { a, _ in a })
    }

    private var active: Bool { SavannahEngine.running && !Browsers.quitting && clearing == 0 }

    private func compare() async {
        guard active, await clearChromiumIfNeeded() else { return }
        await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
            SessionCookies.beforeLoad(in: store) { done.resume() }
        }
        guard active, !SessionCookies.restoring(store) else { return }
        await repairOnce()
        let webkit = await webKitJar()
        guard let chromium = try? await chromiumJar(), active else { return }
        let w = webkit.mapValues { Side(value: $0.value, expires: $0.expiresDate) }
        let c = chromium.mapValues { Side(value: $0.value, expires: $0.expirationDate) }
        let id = Self.key(store)
        let file = Self.ledger(id)
        let marker = "savannah.cookies.webKitOnly." + id
        if opening {
            let previous = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(Agreement.self, from: $0) }
            base = previous?.restore(webkit: w, chromium: c, webKitOnly: Store.settings.bool(forKey: marker)) ?? [:]
        }
        let plan = Self.plan(webkit: w, chromium: c, base: base, lifetimes: lifetimes)
        let changedChromium = !plan.toChromium.isEmpty || !plan.deleteInChromium.isEmpty
        let changedWebKit = !plan.toWebKit.isEmpty || !plan.deleteInWebKit.isEmpty
        if !opening && !changedChromium && !changedWebKit && base == plan.base { return }
        for key in plan.toChromium {
            guard active, let cookie = webkit[key], let made = ChromiumTransfer.chromium(cookie),
                  let url = ChromiumTransfer.url(for: cookie) else { continue }
            try? await profile.setCookie(made, for: url)
        }
        if !plan.deleteInChromium.isEmpty, active {
            // One enumeration, matching only the values we actually saw.
            let gone = chromium.filter { plan.deleteInChromium.contains($0.key) }
            _ = try? await profile.deleteCookies {
                gone[Self.same($0.name, $0.domain, $0.path)]?.value == $0.value
            }
        }
        if changedWebKit, active {
            // Chromium writes can take a while. Don't overwrite a cookie
            // that WebKit renewed while those writes were in flight.
            let current = await webKitJar()
            for key in plan.toWebKit {
                guard active, current[key]?.value == webkit[key]?.value,
                      let cookie = chromium[key].flatMap(Self.webkit) else { continue }
                await store.httpCookieStore.setCookie(cookie)
            }
            for key in plan.deleteInWebKit {
                guard active, let gone = current[key], gone.value == webkit[key]?.value else { continue }
                await store.httpCookieStore.deleteCookie(gone)
            }
            if active { SessionCookies.copied(into: store) }
        }
        if changedChromium, active { try? await profile.flushCookies() }
        // A rejected set is not a subsequent sign-out. A rejected delete
        // must be retried instead of copying the old cookie back.
        guard active else { return }
        let afterW = changedWebKit ? await webKitJar() : webkit
        guard let afterC = changedChromium ? try? await chromiumJar() : chromium, active else { return }
        let confirmed = Self.confirmed(webkit: afterW.mapValues(\.value), chromium: afterC.mapValues(\.value), base: base)
        if opening || confirmed != base {
            if confirmed.isEmpty {
                try? FileManager.default.removeItem(at: file)
            } else if let data = try? JSONEncoder().encode(Agreement(confirmed)) {
                try? data.write(to: file, options: .atomic)
            }
        }
        lifetimes = Dictionary(uniqueKeysWithValues: confirmed.compactMap { key, value -> (String, Lifetime)? in
            guard let w = afterW[key], let c = afterC[key], w.value == value, c.value == value else { return nil }
            return (key, Lifetime(webkit: w.expiresDate, chromium: c.expirationDate))
        })
        base = confirmed
        if opening { Store.settings.removeObject(forKey: marker) }
        opening = false
    }

    nonisolated static func confirmed(webkit: [String: String], chromium: [String: String],
                                      base: [String: String]) -> [String: String] {
        var result = base.filter { webkit[$0.key] != nil || chromium[$0.key] != nil }
        for (key, value) in webkit where chromium[key] == value { result[key] = value }
        return result
    }

    /// No cookie names, sites or values are saved. Matching an old value
    /// tells us which side rotated, even when its new expiry is shorter.
    struct Agreement: Codable {
        private let salt: UUID
        private let digests: Set<Data>

        init(_ values: [String: String]) {
            let salt = UUID()
            self.salt = salt
            digests = Set(values.map { Self.digest(salt, $0.key, $0.value) })
        }

        private static func digest(_ salt: UUID, _ key: String, _ value: String) -> Data {
            Data(SHA256.hash(data: Data((salt.uuidString + key + "\0" + value).utf8)))
        }

        func restore(webkit: [String: Side], chromium: [String: Side], webKitOnly: Bool) -> [String: String] {
            var result: [String: String] = [:]
            for (key, c) in chromium {
                guard let w = webkit[key] else {
                    // Only a known, persistent cookie missing after a
                    // WebKit-only run is evidence of an offline sign-out.
                    if webKitOnly, c.expires != nil, digests.contains(Self.digest(salt, key, c.value)) {
                        result[key] = c.value
                    }
                    continue
                }
                guard w.value != c.value else { continue }
                if digests.contains(Self.digest(salt, key, c.value)) { result[key] = c.value }
                else if digests.contains(Self.digest(salt, key, w.value)) { result[key] = w.value }
            }
            return result
        }
    }

    // MARK: Repairing

    /// Where the doubles an earlier savannah made are taken away, once a
    /// store: it set WebKit's host cookies in Chromium with their host as
    /// a domain, which made each a domain cookie, `.accounts.google.com`
    /// beside the site's own `accounts.google.com`, and carried that back
    /// into WebKit too. Two of a name with different values is what Google
    /// reads as cookies turned off.
    ///
    /// The second key runs it again for the doubles the first left because
    /// the site had renewed its own cookie since (a value of their own):
    /// Microsoft's `buid` and `fpc`, sent stale before the site's own, sent
    /// its sign-in back to the start.
    private var repairKey: String { "savannah.cookies.hostRepair2.\(Self.key(store))" }

    private func repairOnce() async {
        guard !Store.settings.bool(forKey: repairKey) else { return }
        let inWebKit = await store.httpCookieStore.allCookies()
        guard let inChromium = try? await profile.cookies() else { return }
        // The site's own (the host cookie) on either side stands for both.
        let strays = Self.strays(inWebKit.map { ($0.name, $0.domain, $0.path, $0.value, Self.created($0)) }
                                 + inChromium.map { ($0.name, $0.domain, $0.path, $0.value, $0.creationDate) })
        var deleted = false
        for cookie in inWebKit where strays.contains(Self.same(cookie.name, cookie.domain, cookie.path)) {
            await store.httpCookieStore.deleteCookie(cookie)
            deleted = true
        }
        // A store made by identifier says nothing of what was taken from it.
        if deleted { SessionCookies.copied(into: store) }
        if inChromium.contains(where: { strays.contains(Self.same($0.name, $0.domain, $0.path)) }) {
            // Not done until Chromium's are gone too: tried again next time,
            // or the next comparison would carry them back into WebKit.
            do {
                _ = try await profile.deleteCookies { strays.contains(Self.same($0.name, $0.domain, $0.path)) }
                try await profile.flushCookies()
            } catch { return }
        }
        Store.settings.set(true, forKey: repairKey)
    }

    /// Cutoff for known Microsoft sign-in duplicates. Age alone cannot
    /// distinguish other sites' legitimate host and domain cookies.
    nonisolated static let doublesEnded = Date(timeIntervalSince1970: 1_797_422_400) // 2026-12-16 12:00 UTC

    /// The domain cookies `.host` that are doubles of a host cookie `host`
    /// of the same name and path beside them: the same value (a copy), a
    /// `__Host-` name, which a site can't give a domain at all, or one made
    /// for Microsoft's affected sign-in keys before `doublesEnded`.
    /// A domain cookie a site set beside its host cookie later, with a
    /// value of its own, is the site's and stays.
    nonisolated static func strays(_ cookies: [(name: String, domain: String, path: String, value: String, created: Date?)]) -> Set<String> {
        var hostValues: [String: Set<String>] = [:]
        for cookie in cookies where !cookie.domain.hasPrefix(".") {
            hostValues[same(cookie.name, cookie.domain, cookie.path), default: []].insert(cookie.value)
        }
        return Set(cookies.compactMap { cookie -> String? in
            guard cookie.domain.hasPrefix("."),
                  let values = hostValues[same(cookie.name, String(cookie.domain.dropFirst()), cookie.path)],
                  cookie.name.hasPrefix("__Host-") || values.contains(cookie.value)
                    || (cookie.domain.lowercased() == ".login.microsoftonline.com"
                        && ["buid", "fpc"].contains(cookie.name)
                        && (cookie.created.map { $0 < doublesEnded } ?? false)) else { return nil }
            return same(cookie.name, cookie.domain, cookie.path)
        })
    }

    /// When WebKit stored a cookie, if it says.
    nonisolated static func created(_ cookie: HTTPCookie) -> Date? {
        switch cookie.properties?[HTTPCookiePropertyKey("Created")] {
        case let date as Date: return date
        case let seconds as NSNumber: return Date(timeIntervalSinceReferenceDate: seconds.doubleValue)
        default: return nil
        }
    }

    // MARK: Deciding

    struct Side: Equatable {
        var value: String
        var expires: Date?
    }

    /// Remember the expiry each engine actually accepted. Rounding and
    /// lifetime caps can differ even after a successful write.
    struct Lifetime: Equatable {
        var webkit: Date?
        var chromium: Date?
    }

    struct Plan: Equatable {
        var toChromium: Set<String> = []
        var toWebKit: Set<String> = []
        var deleteInChromium: Set<String> = []
        var deleteInWebKit: Set<String> = []
        /// What both sides have once the plan is carried out.
        var base: [String: String] = [:]
    }

    /// What goes which way, from what each side has and what they last
    /// agreed on.
    nonisolated static func plan(webkit: [String: Side], chromium: [String: Side], base: [String: String],
                                 lifetimes: [String: Lifetime] = [:]) -> Plan {
        var plan = Plan()
        for key in Set(webkit.keys).union(chromium.keys).union(base.keys) {
            let w = webkit[key], c = chromium[key], agreed = base[key]
            let wRenewed = lifetimes[key].map { $0.webkit != w?.expires } ?? false
            let cRenewed = lifetimes[key].map { $0.chromium != c?.expires } ?? false
            switch (w, c) {
            case let (w?, c?) where w.value == c.value:
                if w.expires != c.expires, wRenewed != cRenewed {
                    if wRenewed { plan.toChromium.insert(key) } else { plan.toWebKit.insert(key) }
                }
                plan.base[key] = w.value
            case let (w?, nil):
                if agreed == w.value && !wRenewed {
                    // Unchanged here, gone there: signed out there.
                    plan.deleteInWebKit.insert(key)
                } else {
                    plan.toChromium.insert(key)
                    plan.base[key] = w.value
                }
            case let (nil, c?):
                if agreed == c.value && !cRenewed {
                    plan.deleteInChromium.insert(key)
                } else {
                    plan.toWebKit.insert(key)
                    plan.base[key] = c.value
                }
            case let (w?, c?):
                let webkitChanged = w.value != agreed, chromiumChanged = c.value != agreed
                let webkitWins = webkitChanged && !chromiumChanged ? true
                    : chromiumChanged && !webkitChanged ? false
                    : lastsLonger(w, than: c)
                if webkitWins {
                    plan.toChromium.insert(key)
                    plan.base[key] = w.value
                } else {
                    plan.toWebKit.insert(key)
                    plan.base[key] = c.value
                }
            case (nil, nil):
                break // gone from both: nothing left to agree on
            }
        }
        return plan
    }

    /// WebKit's over Chromium's only when it lasts longer: a session
    /// cookie lasts least.
    nonisolated static func lastsLonger(_ a: Side, than b: Side) -> Bool {
        switch (a.expires, b.expires) {
        case let (a?, b?): return a > b
        case (_?, nil): return true
        default: return false
        }
    }

    // MARK: Cookies

    nonisolated static func same(_ name: String, _ domain: String, _ path: String) -> String {
        "\(name)\u{1}\(domain.lowercased())\u{1}\(path.isEmpty ? "/" : path)"
    }

    /// A cookie worth carrying: named, not expired, and not partitioned to
    /// one embedding site (WebKit's own; Chromium lists those unmarked).
    nonisolated static func usable(_ cookie: HTTPCookie) -> HTTPCookie? {
        guard !cookie.name.isEmpty, cookie.expiresDate.map({ $0 > Date() }) ?? true,
              cookie.properties?[HTTPCookiePropertyKey("StoragePartition")] == nil,
              cookie.properties?[HTTPCookiePropertyKey("Partitioned")] == nil else { return nil }
        return cookie
    }

    nonisolated static func usable(_ cookie: CefProfile.Cookie) -> CefProfile.Cookie? {
        guard !cookie.name.isEmpty, cookie.expirationDate.map({ $0 > Date() }) ?? true else { return nil }
        return cookie
    }

    /// Chromium's cookie as WebKit keeps it. SameSite unnamed is left
    /// unnamed: WebKit sends such a cookie as Chromium's `Lax` would not,
    /// which is what WebKit always did with it.
    nonisolated static func webkit(_ cookie: CefProfile.Cookie) -> HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: cookie.name, .value: cookie.value, .domain: cookie.domain,
            .path: cookie.path.isEmpty ? "/" : cookie.path,
        ]
        if cookie.isSecure { properties[.secure] = "TRUE" }
        if cookie.isHTTPOnly { properties[HTTPCookiePropertyKey("HttpOnly")] = "TRUE" }
        if let expires = cookie.expirationDate { properties[.expires] = expires } else { properties[.discard] = "TRUE" }
        switch cookie.sameSite {
        case .strict: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteStrict.rawValue
        case .lax: properties[.sameSitePolicy] = HTTPCookieStringPolicy.sameSiteLax.rawValue
        case .none, .unspecified: break
        }
        return HTTPCookie(properties: properties)
    }
}
