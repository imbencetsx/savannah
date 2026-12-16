import AppKit
import CefKit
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
// What each side last agreed on (`base`, this launch only) says which side
// changed: a cookie changed on one side and not the other goes over; gone
// from one side and unchanged on the other, it goes from the other too.
// Changed on both, or met for the first time on both with different values,
// the one that lasts longer wins, Chromium's when they last alike (it is
// the one being used). A cookie never agreed on this launch is never
// deleted: at launch either side may not have all of its own back yet.
//
// Compared by name, domain and path; only the value counts as a change.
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

    /// Compares `store`'s pair now (before a tab changes engine): done once
    /// that is over, or at once for a store with none.
    static func syncNow(_ store: WKWebsiteDataStore) async {
        guard let pair = pairs[key(store)] else { return }
        _ = await pair.first.value
        await pair.sync()
    }

    static func syncAll() {
        // Once a quit is under way Chromium is closing: nothing more is
        // written to it, or read from it.
        guard !Browsers.quitting else { return }
        for pair in pairs.values { Task { await pair.sync() } }
    }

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
    private var running: Task<Int, Never>?
    /// The first comparison, once WebKit's session cookies of the last run
    /// are back: what it carried into Chromium, for its first page.
    private(set) var first: Task<Int, Never>!

    private init(store: WKWebsiteDataStore, profile: CefProfile) {
        self.store = store
        self.profile = profile
        first = Task { @MainActor [weak self] in
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                SessionCookies.beforeLoad(in: store) { done.resume() }
            }
            return await self?.sync() ?? 0
        }
    }

    /// One comparison; one at a time, a second asked for while one runs
    /// waits for it and runs after. Answers how many went into Chromium.
    @discardableResult
    func sync() async -> Int {
        let before = running
        let run = Task { @MainActor () -> Int in
            _ = await before?.value
            return await compare()
        }
        running = run
        return await run.value
    }

    private func compare() async -> Int {
        guard !Browsers.quitting else { return 0 }
        await repairOnce()
        let webkit = Dictionary(
            (await store.httpCookieStore.allCookies()).compactMap { cookie in
                Self.usable(cookie).map { (Self.same(cookie.name, cookie.domain, cookie.path), $0) }
            }, uniquingKeysWith: { a, _ in a })
        guard let listed = try? await profile.cookies() else { return 0 }
        let chromium = Dictionary(
            listed.compactMap { cookie in
                Self.usable(cookie).map { (Self.same(cookie.name, cookie.domain, cookie.path), $0) }
            }, uniquingKeysWith: { a, _ in a })
        let plan = Self.plan(webkit: webkit.mapValues { Side(value: $0.value, expires: $0.expiresDate) },
                             chromium: chromium.mapValues { Side(value: $0.value, expires: $0.expirationDate) },
                             base: base)
        var toChromium = 0, toWebKit = 0
        // A quit that began while both sides were read leaves them be.
        guard !Browsers.quitting else { return 0 }
        for key in plan.toChromium {
            guard let cookie = webkit[key], let made = ChromiumTransfer.chromium(cookie),
                  let url = ChromiumTransfer.url(for: cookie) else { continue }
            if (try? await profile.setCookie(made, for: url)) != nil { toChromium += 1 }
        }
        for key in plan.toWebKit {
            guard let cookie = chromium[key].flatMap(Self.webkit) else { continue }
            await store.httpCookieStore.setCookie(cookie)
            toWebKit += 1
        }
        for key in plan.deleteInChromium {
            guard let gone = chromium[key] else { continue }
            _ = try? await profile.deleteCookies { $0.name == gone.name && $0.domain == gone.domain && $0.path == gone.path }
        }
        for key in plan.deleteInWebKit {
            guard let gone = webkit[key] else { continue }
            await store.httpCookieStore.deleteCookie(gone)
            toWebKit += 1
        }
        base = plan.base
        // A store made by identifier says nothing of what was set in it:
        // its session cookies are kept as a page finishing would have them.
        if toWebKit > 0 { SessionCookies.copied(into: store) }
        if toChromium > 0 || !plan.deleteInChromium.isEmpty { try? await profile.flushCookies() }
        return toChromium
    }

    // MARK: Repairing

    /// Where the doubles an earlier savannah made are taken away, once a
    /// store: it set WebKit's host cookies in Chromium with their host as
    /// a domain, which made each a domain cookie, `.accounts.google.com`
    /// beside the site's own `accounts.google.com`, and carried that back
    /// into WebKit too. Two of a name with different values is what Google
    /// reads as cookies turned off.
    private var repairKey: String { "savannah.cookies.hostRepair.\(Self.key(store))" }

    private func repairOnce() async {
        guard !Store.settings.bool(forKey: repairKey) else { return }
        let inWebKit = await store.httpCookieStore.allCookies()
        guard let inChromium = try? await profile.cookies() else { return }
        // The site's own (the host cookie) on either side stands for both.
        let strays = Self.strays(inWebKit.map { ($0.name, $0.domain, $0.path, $0.value) }
                                 + inChromium.map { ($0.name, $0.domain, $0.path, $0.value) })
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

    /// The domain cookies `.host` that are doubles of a host cookie `host`
    /// of the same name and path beside them: the same value (a copy), or
    /// a `__Host-` name, which a site can't give a domain at all. A domain
    /// cookie a site set beside its host cookie, with a value of its own,
    /// is the site's and stays.
    nonisolated static func strays(_ cookies: [(name: String, domain: String, path: String, value: String)]) -> Set<String> {
        var hostValues: [String: Set<String>] = [:]
        for cookie in cookies where !cookie.domain.hasPrefix(".") {
            hostValues[same(cookie.name, cookie.domain, cookie.path), default: []].insert(cookie.value)
        }
        return Set(cookies.compactMap { cookie -> String? in
            guard cookie.domain.hasPrefix("."),
                  let values = hostValues[same(cookie.name, String(cookie.domain.dropFirst()), cookie.path)],
                  cookie.name.hasPrefix("__Host-") || values.contains(cookie.value) else { return nil }
            return same(cookie.name, cookie.domain, cookie.path)
        })
    }

    // MARK: Deciding

    struct Side: Equatable {
        var value: String
        var expires: Date?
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
    nonisolated static func plan(webkit: [String: Side], chromium: [String: Side], base: [String: String]) -> Plan {
        var plan = Plan()
        for key in Set(webkit.keys).union(chromium.keys).union(base.keys) {
            let w = webkit[key], c = chromium[key], agreed = base[key]
            switch (w, c) {
            case let (w?, c?) where w.value == c.value:
                plan.base[key] = w.value
            case let (w?, nil):
                if agreed == w.value {
                    // Unchanged here, gone there: signed out there.
                    plan.deleteInWebKit.insert(key)
                } else {
                    plan.toChromium.insert(key)
                    plan.base[key] = w.value
                }
            case let (nil, c?):
                if agreed == c.value {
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
