import AppKit
import WebKit

/// Spoof Mode, per website (ported from oasis). The websites it applies to
/// and the features it turns on, kept in Settings › Spoof Mode and in the
/// site card. A selected website includes its embedded frames; turning it on
/// or off for a site reloads that site's tabs once the change is in place,
/// so each page starts over in the new mode. A change to the features
/// applies at once to every page already spoofed.
@MainActor
final class SpoofStore: ObservableObject {
    static let shared = SpoofStore()

    @Published private(set) var sites: [SpoofSite]
    @Published var settings: SpoofSettings {
        didSet {
            guard settings != oldValue else { return }
            settings.save()
            identityChanged = settings.identity != oldValue.identity
            refreshOpenPages()
        }
    }
    /// Whether the last settings change moved the reported identity, which a
    /// page's network requests only carry from its next load.
    private var identityChanged = false

    private init() {
        sites = SpoofSite.load()
        settings = SpoofSettings.load()
        SpoofPresence.start()
    }

    // MARK: - which websites

    func site(for url: URL?) -> SpoofSite? {
        guard let host = SpoofSite.host(of: url) else { return nil }
        return sites.first { $0.matches(host: host) }
    }

    func applies(to url: URL?) -> Bool { site(for: url) != nil }

    /// The script for a new document, when Spoof Mode applies there.
    func script(for url: URL?, sharedDisplay: SpoofLock.Display?) -> String? {
        guard applies(to: url) else { return nil }
        let display = settings.fullscreen ? sharedDisplay : nil
        let nudgeEvery = SpoofPresence.scriptEvery
        if let cached, cached.settings == settings, cached.display == display,
           cached.nudgeEvery == nudgeEvery { return cached.source }
        let source = SpoofMode.source(settings, display: display)
        cached = (settings, display, nudgeEvery, source)
        return source
    }
    private var cached: (settings: SpoofSettings, display: SpoofLock.Display?, nudgeEvery: Int, source: String)?

    /// The fixed layout of this tab's page under the fullscreen lock: a
    /// share's own display while one is on; otherwise, with Resolution lock
    /// on as well, the one the tab holds all the time, as in oasis
    /// (SpoofTab.heldDisplay). `url`: the page on its way, when a navigation
    /// has just been decided.
    func lockedDisplay(for tab: Tab, url: URL? = nil) -> SpoofLock.Display? {
        guard settings.fullscreen, applies(to: url ?? tab.built?.url ?? tab.pageAddress) else { return nil }
        if let shared = tab.spoof.sharing.lockedDisplay { return shared }
        return settings.resolutionLock ? tab.spoof.heldDisplay() : nil
    }

    /// The rule of a parent domain that is all that puts this website in
    /// Spoof Mode (example.com, with its subdomains, for mail.example.com);
    /// nil when a rule names this host, or none applies.
    func coveringRule(for url: URL?) -> SpoofSite? {
        guard let host = SpoofSite.host(of: url), let existing = site(for: url),
              !sites.contains(where: { $0.host == host }) else { return nil }
        return existing
    }

    /// The toolbar's switch: on or off for exactly this website. False when
    /// it changed nothing: a rule for a parent domain covers this website,
    /// and turning that off here would turn it off for every one of its
    /// subdomains, so it stays for Settings › Spoof Mode to change.
    @discardableResult
    func toggle(_ url: URL?) -> Bool {
        guard let host = SpoofSite.host(of: url) else { return false }
        if site(for: url) != nil {
            guard let exact = sites.first(where: { $0.host == host }) else { return false }
            // A parent's rule covering it too: taking this one away changes
            // nothing on the page, so that one is for Settings as well.
            guard !sites.contains(where: { $0 != exact && $0.matches(host: host) }) else { return false }
            remove(exact)
        } else {
            add(SpoofSite(host: host))
        }
        return true
    }

    @discardableResult
    func set(_ on: Bool, for url: URL?) -> Bool {
        on == applies(to: url) || toggle(url)
    }

    func add(_ site: SpoofSite) {
        guard !sites.contains(where: { $0.host == site.host }) else { return }
        let before = sites
        sites.append(site)
        sites.sort { $0.host < $1.host }
        sitesChanged(from: before)
    }

    func remove(_ site: SpoofSite) {
        let before = sites
        sites.removeAll { $0.host == site.host }
        sitesChanged(from: before)
    }

    func setIncludesSubdomains(_ on: Bool, for site: SpoofSite) {
        guard let index = sites.firstIndex(where: { $0.host == site.host }), sites[index].includeSubdomains != on else { return }
        let before = sites
        sites[index].includeSubdomains = on
        sitesChanged(from: before)
    }

    private func sitesChanged(from before: [SpoofSite]) {
        SpoofSite.save(sites)
        // Every tab whose answer changed reloads, after its next document's
        // scripts and identity are in place.
        for tab in Self.openTabs() {
            guard let url = tab.pageAddress, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else { continue }
            let host = SpoofSite.host(of: url) ?? ""
            let was = before.contains { $0.matches(host: host) }
            guard was != applies(to: url) else { continue }
            // Turned on, the lock takes the display the page is on now.
            tab.spoof.releaseHeld()
            tab.rearm()
            // Spoof Mode works in WebKit: a Chromium page turned on moves.
            if tab.chromium != nil, applies(to: url) {
                // Its sign-ins in WebKit first (EngineCookies).
                Task { @MainActor [weak tab] in
                    guard let store = tab?.store else { return }
                    await EngineCookies.syncNow(store)
                    tab?.go(to: url)
                }
                continue
            }
            if let web = tab.built {
                if !applies(to: url) { tab.spoof.restore() }
                tab.spoof.refreshScheduling()
                web.spoofDisplay = lockedDisplay(for: tab)
                tab.reload()
            }
        }
    }

    /// Feature switches apply at once: the next documents' scripts, and the
    /// documents already up in every frame.
    private func refreshOpenPages() {
        for tab in Self.openTabs() where applies(to: tab.pageAddress) {
            // As oasis reconfigured a page: the lock's display taken anew.
            tab.spoof.releaseHeld()
            tab.rearm()
            tab.built?.spoofDisplay = lockedDisplay(for: tab)
            tab.spoof.apply(settings)
        }
        if identityChanged { identityChanged = false }
    }

    /// Every tab with a page, including spaces that are out of sight and
    /// small windows' pages.
    static func openTabs() -> [Tab] {
        var seen = Set<ObjectIdentifier>()
        return (Browsers.all.flatMap { $0.tabs + $0.parkedTabs } + LittleWindow.all.map(\.tab))
            .filter { seen.insert(ObjectIdentifier($0)).inserted }
    }
}

/// The User-Agent a spoofed page's requests carry, set on the page's own
/// preferences as each navigation is decided (Safari's per-site User-Agent
/// takes the same road). The names are outside the public framework, so
/// they are asked for first; without them the view's own customUserAgent
/// is used instead.
enum SpoofAgent {
    @MainActor static func apply(to preferences: WKWebpagePreferences, in webView: WKWebView, for url: URL) {
        // A page about to load is locked if Spoof Mode's fullscreen lock is
        // on for where it goes, at the display its tab holds; otherwise not.
        // A share ends as its page goes (SpoofSharing).
        if let page = webView as? PageView {
            let tab = SpoofStore.openTabs().first { $0.built === webView }
            page.spoofDisplay = tab.flatMap { SpoofStore.shared.lockedDisplay(for: $0, url: url) }
        }
        let spoofed = SpoofStore.shared.applies(to: url)
            || carries(from: webView.url, carried: carrying.contains(webView), to: url, isSpoofed: SpoofStore.shared.applies(to:))
        if spoofed && !SpoofStore.shared.applies(to: url) { carrying.add(webView) } else { carrying.remove(webView) }
        let identity = spoofed ? SpoofStore.shared.settings.identity : nil
        let setAgent = NSSelectorFromString("_setCustomUserAgent:")
        let setPlatform = NSSelectorFromString("_setCustomNavigatorPlatform:")
        if preferences.responds(to: setAgent) {
            if let identity {
                preferences.perform(setAgent, with: identity.userAgent as NSString)
                if preferences.responds(to: setPlatform) {
                    preferences.perform(setPlatform, with: identity.platform.navigatorPlatform as NSString)
                }
            }
            // A page leaving a spoofed site gets fresh preferences, without one.
            if webView.customUserAgent != nil, webView.customUserAgent == spoofedAgent(webView) {
                webView.customUserAgent = nil
            }
            return
        }
        let wanted = identity?.userAgent
        if webView.customUserAgent != wanted { webView.customUserAgent = wanted }
    }

    /// The pages a spoofed site's sign-in goes through, which report the
    /// identity the site's page did until the sign-in is over. Reached by a
    /// redirect, the first of them carries the site's User-Agent anyway (a
    /// redirect keeps its navigation's); the next, a navigation of its own,
    /// would carry WebKit's, and Microsoft's sign-in, seeing the browser
    /// change halfway, starts over: "Let's keep your account secure",
    /// Next, and back to it, round and round.
    nonisolated static let signInHosts: Set<String> = [
        "login.microsoftonline.com", "login.microsoft.com", "login.windows.net", "login.live.com",
        "account.live.com", "mysignins.microsoft.com", "account.activedirectory.windowsazure.com",
        "device.login.microsoftonline.com", "autologon.microsoftazuread-sso.com",
    ]

    /// Views whose sign-in page reports a spoofed site's identity.
    @MainActor private static let carrying = NSHashTable<WKWebView>.weakObjects()

    /// Whether a page going to `url` keeps the identity of a spoofed site
    /// it comes from: only a sign-in page, coming from a spoofed site's page
    /// or from a sign-in page that kept it.
    nonisolated static func carries(from current: URL?, carried: Bool, to url: URL,
                                    isSpoofed: (URL?) -> Bool) -> Bool {
        guard let host = url.host()?.lowercased(), signInHosts.contains(host) else { return false }
        if let from = current?.host()?.lowercased(), signInHosts.contains(from) { return carried }
        return isSpoofed(current)
    }

    private static func spoofedAgent(_ webView: WKWebView) -> String? {
        let agents = SpoofBrowser.allCases.flatMap { browser in
            SpoofPlatform.allCases.map { SpoofIdentity(browser: browser, platform: $0).userAgent }
        }
        return agents.contains(webView.customUserAgent ?? "") ? webView.customUserAgent : nil
    }
}

/// One tab's Spoof Mode: the frames its page has (for settings applied to a
/// page already up, and for pages coming back from the back/forward cache)
/// and its screen sharing.
@MainActor
final class SpoofTab: NSObject {
    weak var tab: Tab?
    /// The frames of the page up now, by the token each one's tracker made.
    private var frames: [String: WKFrameInfo] = [:]
    private var scheduling: InactiveSchedulingActivity?
    let sharing = SpoofSharing()
    /// The display the fullscreen lock holds this tab's page at, oasis's
    /// lockedResolution: taken once the lock is first wanted, and kept as the
    /// window is resized or goes in and out of full screen, so the page's
    /// layout, size and shape never change. Taken anew when the site or the
    /// settings change.
    private(set) var held: SpoofLock.Display?

    static let framesName = "oasisFrames"
    static let world = WKContentWorld.world(name: "Oasis frame coverage")

    /// Reports each frame of a spoofed page as it starts, as it comes back
    /// from the back/forward cache, and as it goes.
    static let tracker = """
        (() => {
          const token = Date.now().toString(36) + Math.random().toString(36);
          const send = body => { try { window.webkit?.messageHandlers?.oasisFrames?.postMessage({token, ...body}); } catch (_) {} };
          addEventListener('pagehide', () => send({alive: false}), true);
          send({alive: true, cached: false});
          addEventListener('pageshow', event => {
            if (event.persisted) send({alive: true, cached: true});
          }, true);
        })();
        """

    init(tab: Tab) {
        self.tab = tab
        super.init()
        sharing.owner = self
    }

    /// The handlers a page needs; its controller has just been cleared of
    /// them (Web.release).
    func install(on controller: WKUserContentController) {
        controller.add(self, contentWorld: Self.world, name: Self.framesName)
        controller.addScriptMessageHandler(sharing, contentWorld: .page, name: SpoofSharing.name)
    }

    static func release(_ controller: WKUserContentController) {
        controller.removeScriptMessageHandler(forName: framesName, contentWorld: world)
        controller.removeScriptMessageHandler(forName: SpoofSharing.name, contentWorld: .page)
    }

    private var lockedDisplay: SpoofLock.Display? {
        tab.flatMap { SpoofStore.shared.lockedDisplay(for: $0) }
    }

    /// The held display, taken now from the screen of the tab's window if
    /// there is none yet.
    func heldDisplay() -> SpoofLock.Display {
        if let held { return held }
        let window = tab?.built?.window ?? tab.flatMap { tab in
            Browsers.all.first { $0.tabs.contains { $0 === tab } || $0.parkedTabs.contains { $0 === tab } }?.window
        }
        let display = SpoofLock.display(for: window)
        held = display
        return display
    }

    /// Forget the held display; the next lock takes it again.
    func releaseHeld() { held = nil }

    /// The lock on or off as a share starts or ends: the page's script
    /// first, in every frame, then the page laid out anew, and the next
    /// documents' script as it now is.
    func shareChanged() {
        guard let tab else { return }
        let store = SpoofStore.shared
        guard store.applies(to: tab.built?.url ?? tab.pageAddress) else { return }
        apply(store.settings)
        tab.rearm()
        tab.built?.spoofDisplay = lockedDisplay
    }

    /// Switching tabs detaches the old view. Keep spoofed pages runnable
    /// while their site is selected in Spoof Mode.
    func refreshScheduling() {
        guard let web = tab?.built else { return }
        if SpoofStore.shared.applies(to: web.url) {
            if scheduling == nil { scheduling = InactiveSchedulingActivity(preferences: web.configuration.preferences) }
        } else {
            scheduling?.end()
            scheduling = nil
        }
    }

    /// WebKit's popup configuration shares preferences with its opener.
    func isolatePopupScheduling(in configuration: WKWebViewConfiguration) {
        let preferences = configuration.preferences
        guard preferences.responds(to: NSSelectorFromString("copyWithZone:")),
              let copy = preferences.copy() as? WKPreferences else { return }
        copy.inactiveSchedulingPolicy = InactiveSchedulingActivity.originalPolicy(for: preferences)
        configuration.preferences = copy
    }

    /// New settings, into every frame of the page already up.
    func apply(_ settings: SpoofSettings) {
        let source = SpoofMode.frameSource(settings, display: lockedDisplay)
        for (token, frame) in frames {
            run(source, in: frame, token: token, retryPresenceStop: !settings.stayActive && frame.isMainFrame)
        }
        if !settings.screenshare { sharing.stop() }
    }

    /// Spoof Mode turned off for the site: every frame's patches come off
    /// before the reload, and any share ends.
    func restore() {
        sharing.stop()
        for (token, frame) in frames { run(SpoofMode.frameRestoreSource, in: frame, token: token) }
        frames.removeAll()
    }

    /// The page is going: its frames go with it.
    func leaving() { frames.removeAll() }

    func close() {
        sharing.close()
        frames.removeAll()
        scheduling?.end()
        scheduling = nil
    }

    private func run(_ source: String, in frame: WKFrameInfo, token: String, retryPresenceStop: Bool = false) {
        guard let web = tab?.built else { return }
        web.evaluateJavaScript(source, in: frame, in: .page) { [weak self] result in
            MainActor.assumeIsolated {
                guard let self, self.frames[token] === frame else { return }
                // Only a frame that is really gone is forgotten.
                if case .failure(let error) = result, Self.frameGone(error) {
                    self.frames.removeValue(forKey: token)
                    return
                }
                guard retryPresenceStop else { return }
                if case .success(let value) = result, value as? Bool == true { return }
                // Use the current setting after a transient evaluation failure.
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                    let store = SpoofStore.shared
                    guard let self, self.frames[token] === frame, !store.settings.stayActive,
                          let tab = self.tab, store.applies(to: tab.built?.url ?? tab.pageAddress) else { return }
                    self.run(SpoofMode.frameSource(store.settings, display: self.lockedDisplay), in: frame, token: token)
                }
            }
        }
    }

    private static func frameGone(_ error: Error) -> Bool {
        let error = error as NSError
        return error.domain == WKError.errorDomain && error.code == WKError.Code.javaScriptInvalidFrameTarget.rawValue
    }
}

extension SpoofTab: WKScriptMessageHandler {
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any], let token = body["token"] as? String,
              let tab, message.webView === tab.built else { return }
        if body["alive"] as? Bool == false { frames.removeValue(forKey: token); return }
        let isNew = frames[token] == nil
        frames[token] = message.frameInfo
        let store = SpoofStore.shared
        let pageURL = tab.built?.url ?? tab.pageAddress
        // A document back from the cache missed document-start injection and
        // carries whatever was set when it left: brought up to date.
        if body["cached"] as? Bool == true {
            let applies = store.applies(to: pageURL)
            run(applies ? SpoofMode.frameSource(store.settings, display: lockedDisplay) : SpoofMode.frameRestoreSource,
                in: message.frameInfo, token: token,
                retryPresenceStop: applies && !store.settings.stayActive && message.frameInfo.isMainFrame)
        } else if isNew, store.applies(to: pageURL) {
            // Every frame normally has it from the start; one that doesn't
            // or started with an outdated presence setting is brought up to date.
            let state = "window['\(SpoofMode.stateKey)']"
            let matches = "\(state)?.version === \(SpoofMode.version) && \(state).stayActive === \(store.settings.stayActive)"
            tab.built?.evaluateJavaScript(matches, in: message.frameInfo, in: .page) { [weak self] result in
                MainActor.assumeIsolated {
                    guard let self, self.frames[token] === message.frameInfo, store.applies(to: pageURL) else { return }
                    if case .success(let value) = result, value as? Bool == true { return }
                    self.run(SpoofMode.frameSource(store.settings, display: self.lockedDisplay), in: message.frameInfo, token: token,
                             retryPresenceStop: !store.settings.stayActive && message.frameInfo.isMainFrame)
                }
            }
        }
    }
}

// MARK: - the browser's side

extension Tab {
    var supportsSpoofMode: Bool { !isBlank && SpoofSite.host(of: pageAddress) != nil }
}

extension Browser {
    /// Whether Spoof Mode is on for the page in front.
    var spoofed: Bool { SpoofStore.shared.applies(to: active?.pageAddress) }

    /// Whether the page in front is a website Spoof Mode can be turned on for.
    var canSpoof: Bool { active?.supportsSpoofMode == true }

    /// Toggle the mode for the tab the site controls describe, or the front
    /// tab when invoked from the View menu.
    func toggleSpoof(for target: Tab? = nil) {
        guard let tab = target ?? active, tab.supportsSpoofMode else { return }
        if ClipboardTyping.shared.isTyping { ClipboardTyping.shared.stop() }
        // Covered by a parent domain's rule: that rule is changed in Settings.
        if !SpoofStore.shared.toggle(tab.pageAddress) { showSpoofSettings() }
    }

    /// Settings › Spoof Mode.
    func showSpoofSettings() {
        show(InternalPage(.settings, SettingsPanel.Page.spoof.rawValue))
    }

    /// Edit › Type Clipboard: on any page, Spoof Mode on for it or not.
    func typeClipboard() {
        ClipboardTyping.shared.toggle()
    }
}

/// The fullscreen lock's geometry: the display a page is on, and the page
/// laid out at that display's size and scaled to fit the room it has (the
/// rest left as bars), as a full-screen browser on that display would be.
@MainActor
enum SpoofLock {
    struct Display: Equatable {
        var size: CGSize
        var scale: CGFloat
    }

    /// The screen under `window`, in points (CSS pixels), and its pixel ratio.
    static func display(for window: NSWindow?) -> Display {
        let screen = window?.screen ?? NSScreen.main ?? NSScreen.screens.first
        guard let screen, screen.frame.width >= 2, screen.frame.height >= 2 else {
            return Display(size: CGSize(width: 1920, height: 1080), scale: 2)
        }
        return Display(size: CGSize(width: screen.frame.width.rounded(), height: screen.frame.height.rounded()),
                       scale: screen.backingScaleFactor)
    }

    /// The largest rectangle of `resolution`'s shape inside `bounds`,
    /// centred, and the zoom that lays the page out at `resolution` in it.
    static func fit(_ resolution: CGSize, in bounds: CGRect) -> (frame: CGRect, scale: CGFloat) {
        guard resolution.width > 0, resolution.height > 0, bounds.width > 0, bounds.height > 0 else { return (bounds, 1) }
        let fit = min(bounds.width / resolution.width, bounds.height / resolution.height)
        // The width on whole points; the zoom from it; and the height that
        // zoom gives exactly, unrounded — rounded, the page's height came
        // out a pixel off at some sizes, and changed as the window did.
        let width = max(1, (resolution.width * fit).rounded(.down))
        let scale = width / resolution.width
        let height = resolution.height * scale
        let frame = CGRect(x: bounds.minX + ((bounds.width - width) / 2).rounded(),
                           y: bounds.minY + ((bounds.height - height) / 2).rounded(),
                           width: width, height: height)
        return (frame, scale)
    }
}

extension SpoofTab {
    /// The scripts Spoof Mode adds to a page on a website it is on for:
    /// first of all, in the page's own world and every frame, so nothing the
    /// page runs sees the browser before it does. Part of the tab's script
    /// list (Tab.arm) rather than added beside it, or the next navigation's
    /// re-arming took it away.
    func scripts(for url: URL?) -> [(String, WKContentWorld)] {
        let display = tab.flatMap { SpoofStore.shared.lockedDisplay(for: $0, url: url) }
        guard let spoofed = SpoofStore.shared.script(for: url, sharedDisplay: display) else { return [] }
        return [(spoofed, .page), (SpoofTab.tracker, SpoofTab.world)]
    }
}
