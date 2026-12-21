import AppKit
import CefKit
import Observation
import SwiftUI
import WebKit

/// Chromium needs its NSApplication subclass before SwiftUI starts. A change
/// takes effect on relaunch so an open tab never silently changes cookie jars.
@MainActor
enum SavannahEngine {
    nonisolated static let key = "savannah.chromium"
    private(set) static var startupError: String?
    static var running: Bool { CefRuntime.shared.isRunning }
    static var bundled: Bool {
        guard let frameworks = Bundle.main.privateFrameworksURL else { return false }
        return ["Chromium Embedded Framework.framework/Chromium Embedded Framework",
                "Search Helper.app/Contents/MacOS/Search Helper"].allSatisfy {
            FileManager.default.isExecutableFile(atPath: frameworks.appendingPathComponent($0).path)
        }
    }

    static func start() {
        guard Store.settings.bool(forKey: key), bundled else { return }
        guard BrowserProxy.shared.value.mode == .system else {
            startupError = "Custom browser proxies require WebKit."
            return
        }
        var configuration = CefRuntime.Configuration.embedded
        configuration.rootCacheDirectory = Store.folder.appendingPathComponent("Chromium", isDirectory: true)
        configuration.safeStorage = Store.testing ? .mockKeychain : .keychain
        // Session cookies (many sites' sign-ins) kept over a relaunch, as
        // SessionCookies keeps WebKit's: off in CefKit's embedded defaults.
        configuration.persistsSessionCookies = true
        // The extensions you installed, in Chromium too (ChromiumExtensions).
        configuration.isOffscreenRenderingEnabled = true // Extension popovers only.
        ChromiumExtensions.start(&configuration)
        // A test run's camera and microphone are Chromium's own fakes: no
        // device of the Mac, and no question from macOS (ChromiumCapture).
        // Its fake screen is shared without asking anyone, so a probe that
        // asks about the screen turns the fakes off and only ever says no.
        if Store.testing, !Store.settings.bool(forKey: "savannah.probe.realDevices") {
            configuration.extraCommandLineSwitches.updateValue(nil, forKey: "use-fake-device-for-media-stream")
        }
        // A probe's window is hidden and takes no click, which the screen
        // otherwise needs before a page may ask for it.
        if Store.testing { configuration.extraCommandLineSwitches["disable-blink-features"] = "GetDisplayMediaRequiresUserActivation" }
        do {
            try CefRuntime.shared.initialize(configuration: configuration)
        } catch {
            startupError = error.localizedDescription
            NSLog("Savannah could not start Chromium: %@", error.localizedDescription)
        }
    }

    nonisolated static func supports(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http" else { return false }
        return url.host()?.isEmpty == false
    }

    static func accepts(_ url: URL, in tab: Tab) -> Bool {
        running && !tab.webKitOnly && !tab.shy && !tab.bench && tab.store.isPersistent
            && BrowserProxy.shared.value.mode == .system
            && (supports(url) || (SavannahDeveloper.openingBlank && SavannahDeveloper.blank(url))) && !needsWebKit(url)
            // Spoof Mode's identity and page fakes are WebKit's.
            && !SpoofStore.shared.applies(to: url)
    }

    // MARK: Sites whose video needs WebKit

    /// Chromium as CEF ships it plays no H.264 or AAC (licensed codecs left
    /// out of its builds), and many sites' players offer nothing else:
    /// Instagram's, Facebook's, X's say "Sorry, we're having trouble playing
    /// this video". Such a site, seen failing, goes to WebKit, which plays
    /// them, from then on.
    nonisolated static let webKitSitesKey = "savannah.chromium.webKitSites"

    static var webKitSites: [String] {
        get { Store.settings.stringArray(forKey: webKitSitesKey) ?? [] }
        set { Store.settings.set(newValue, forKey: webKitSitesKey) }
    }

    /// The site, as kept: the host without www.
    static func site(of url: URL) -> String? {
        guard let host = url.host()?.lowercased(), !host.isEmpty else { return nil }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    /// Whether `url` is on a site (or under one) kept for WebKit.
    static func needsWebKit(_ url: URL) -> Bool {
        guard let host = url.host()?.lowercased() else { return false }
        return webKitSites.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    static func keepForWebKit(_ url: URL) {
        guard let site = site(of: url), !needsWebKit(url) else { return }
        webKitSites.append(site)
    }

    /// Watches the page's video for what Chromium can't play: an H.264 or
    /// AAC stream refused (MediaSource), a video that fails to decode, or a
    /// player that asked only for those codecs, was told no, and has
    /// nothing else to offer. Says so once, through the page's bridge.
    static let mediaScript = """
    (function () {
      if (window.__savannahMedia) return;
      window.__savannahMedia = true;
      var told = false, askedOpen = false, refusedLicensed = false;
      var licensed = /avc1|avc3|mp4a|hvc1|hev1|h264|aac|mp3|mpeg/i, open = /vp8|vp9|vp09|av01|opus|vorbis|webm/i;
      // The pin's speaker only needs to know whether a player is making sound.
      // Update from media events; idle pages do not need a poll.
      var lastPlaying, retry = 0, leaving = false, retryPending = false;
      function reportPlayback() {
        var playing = !leaving && Array.from(document.querySelectorAll('video,audio')).some(function (m) {
          return !m.paused && !m.ended && !m.muted && m.volume > 0 && m.readyState >= 2;
        });
        if (playing === lastPlaying) return;
        var bridge = window.\(mediaBridgeName);
        if (!bridge || !bridge.playback) {
          if (!leaving && retry < 10 && !retryPending) {
            retry++;
            retryPending = true;
            setTimeout(function () { retryPending = false; reportPlayback(); }, 100);
          }
          return;
        }
        retry = 0;
        lastPlaying = playing;
        bridge.playback({ playing: playing }).catch(function () {});
      }
      ['playing', 'pause', 'ended', 'emptied', 'volumechange'].forEach(function (name) {
        document.addEventListener(name, reportPlayback, true);
      });
      window.addEventListener('pageshow', function () { leaving = false; reportPlayback(); });
      window.addEventListener('pagehide', function () { leaving = true; reportPlayback(); });
      function tell(why, tries) {
        if (told) return;
        var bridge = window.\(mediaBridgeName);
        if (!bridge || !bridge.unsupported) {
          if ((tries || 0) < 20) setTimeout(function () { tell(why, (tries || 0) + 1); }, 250);
          return;
        }
        told = true;
        try { bridge.unsupported({ why: why }).catch(function () {}); } catch (e) {}
      }
      function playerOnPage() {
        return Array.prototype.some.call(document.querySelectorAll('video'), function (v) {
          var r = v.getBoundingClientRect(); return r.width >= 160 && r.height >= 90;
        });
      }
      function asked(type, yes) {
        type = String(type || '');
        if (open.test(type)) askedOpen = true;
        else if (!yes && licensed.test(type)) {
          refusedLicensed = true;
          setTimeout(function () { if (refusedLicensed && !askedOpen && playerOnPage()) tell('asked'); }, 2500);
        }
      }
      if (window.MediaSource) {
        var supported = MediaSource.isTypeSupported;
        MediaSource.isTypeSupported = function (type) { var r = supported.call(MediaSource, type); asked(type, r); return r; };
        var add = MediaSource.prototype.addSourceBuffer;
        MediaSource.prototype.addSourceBuffer = function (type) {
          try { return add.call(this, type); }
          catch (e) { if (licensed.test(String(type))) tell('refused'); throw e; }
        };
      }
      var canPlay = HTMLMediaElement.prototype.canPlayType;
      HTMLMediaElement.prototype.canPlayType = function (type) { var r = canPlay.call(this, type); asked(type, r !== ''); return r; };
      document.addEventListener('error', function (e) {
        var v = e.target;
        if (!(v instanceof HTMLVideoElement) || !v.error || (v.error.code !== 3 && v.error.code !== 4)) return;
        var r = v.getBoundingClientRect();
        if (r.width >= 160 && r.height >= 90 && (refusedLicensed || /\\.(mp4|m4v|mov)(\\?|$)/i.test(v.currentSrc || ''))) tell('failed');
      }, true);
    })();
    """
    static let mediaBridgeName = "savannahMediaBridge"
}

struct SavannahEnginePicker: View {
    @AppStorage(SavannahEngine.key, store: Store.settings) private var chromium = false

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Picker("Browser engine", selection: $chromium) {
                Text("WebKit").tag(false)
                Text("Chromium (Beta)").tag(true).disabled(!SavannahEngine.bundled)
            }
            .labelsHidden().pickerStyle(.menu).fixedSize()
            .onChange(of: chromium) { _, on in
                if !on { EngineCookies.leavingChromium() }
            }
            if !SavannahEngine.bundled {
                Text("Chromium unavailable").font(.caption)
            } else if chromium, let error = SavannahEngine.startupError {
                Text("Using WebKit").font(.caption).help(error)
            } else if chromium != SavannahEngine.running {
                Text("Relaunch to apply").font(.caption)
            }
        }
    }
}

/// One native Chromium page per tab. The existing stage moves the same view
/// between panes. Never load a second copy of the document in WKWebView.
@MainActor
final class ChromiumPage: CefPageDelegate {
    weak var tab: Tab?
    let page: CefPage
    let view: CefWindowedPageView
    private var veil: ChromiumVeil? // [savannah] dark over a new page till it paints
    private var lastFind: CefPage.FindResult?

    init(tab: Tab, url: URL) {
        self.tab = tab
        var config = CefPage.Configuration()
        config.allowsBackForwardNavigationGestures = true
        // Dark where nothing is painted yet in a dark window, as WebKit is
        // (ChromiumCanvas).
        let browser = tab.delegate as? Browser
        let dark = ChromiumCanvas.isDark(browser?.window?.effectiveAppearance ?? NSApp.effectiveAppearance)
        config.backgroundColor = ChromiumCanvas.colour(dark: dark)
        let painted = CefBridge(name: ChromiumVeil.bridgeName)
        if dark {
            config.userScripts.append(CefUserScript(source: ChromiumCanvas.script, injectionTime: .documentStart, frames: .mainFrame))
            config.bridges.append(painted)
        }
        // A space with independent sign-ins has its own persistent store.
        if let identifier = tab.store.identifier {
            config.profile = .persistent(id: identifier.uuidString.lowercased())
        }
        // The Search button over selected words, as on a WebKit page: the
        // same script, talking back through a bridge of the page's own.
        let selection = CefBridge(name: SelectionSearch.bridgeName)
        if SelectionSearch.wanted {
            config.userScripts.append(CefUserScript(source: SelectionSearch.script, injectionTime: .documentEnd, frames: .mainFrame))
            config.bridges.append(selection)
        }
        // Video Chromium can't play sends the site to WebKit.
        let media = CefBridge(name: SavannahEngine.mediaBridgeName)
        config.userScripts.append(CefUserScript(source: SavannahEngine.mediaScript, injectionTime: .documentStart, frames: .mainFrame))
        config.bridges.append(media)
        page = CefPage(configuration: config)
        view = CefWindowedPageView(page: page)
        if dark {
            veil = ChromiumVeil(over: view, colour: ChromiumCanvas.dark)
            painted.handle("painted") { [weak self] (_: [String: String]) in self?.veil?.lift() }
        }
        page.delegate = self
        page.profile.delegate = ChromiumProfilePolicy.shared
        ChromiumExtensions.saw(page.profile)
        EngineCookies.pair(tab.store, page.profile)
        load(url)
        media.handle("playback") { [weak self] (message: [String: Bool]) in
            guard let self, !self.isClosing, let tab = self.tab,
                  let playing = message["playing"], tab.noisy != playing else { return }
            tab.noisy = playing
        }
        media.handle("unsupported") { [weak self] (_: [String: String]) in
            guard let self, !self.isClosing, let tab = self.tab, let url = self.page.url,
                  SavannahEngine.supports(url) else { return }
            SavannahEngine.keepForWebKit(url)
            // Once this call has returned: going to WebKit closes this page.
            // Its sign-ins in WebKit first (EngineCookies).
            let store = tab.store
            Task { @MainActor [weak tab] in
                await EngineCookies.syncNow(store)
                guard let tab else { return }
                tab.go(to: url)
                (tab.delegate as? Browser)?.announce("Chromium can't play this site's video: it opens in WebKit now")
            }
        }
        selection.handle("selection") { [weak self] (message: SelectionMessage) in
            guard let self, !self.isClosing, let tab = self.tab else { return }
            SelectionSearch.shared.received(message.body, over: self.view) { [weak tab] text in
                guard let tab else { return }
                tab.onSearch?(tab, text)
            }
        }
    }

    /// What the selection script sends: the words and where they are, or
    /// `hide`.
    private struct SelectionMessage: Decodable {
        var hide: Bool?
        var text: String?
        var x, y, w, h, vw, vh: Double?

        /// As WebKit hands a message over, for `SelectionSearch.Selected`.
        var body: [String: Any] {
            var body: [String: Any] = [:]
            if hide == true { body["hide"] = true }
            if let text { body["text"] = text }
            for (key, value) in [("x", x), ("y", y), ("w", w), ("h", h), ("vw", vw), ("vh", vh)] {
                if let value { body[key] = NSNumber(value: value) }
            }
            return body
        }
    }

    /// Don't let an unauthenticated first request redirect the tab or
    /// replace a sign-in before the jars agree. A later address wins.
    private var pendingLoad: Task<Void, Never>?

    func load(_ url: URL) {
        pendingLoad?.cancel()
        guard let store = tab?.store else { return }
        pendingLoad = Task { @MainActor [weak self] in
            await EngineCookies.syncNow(store)
            guard !Task.isCancelled, let self, !self.isClosing, !Browsers.quitting else { return }
            self.pendingLoad = nil
            guard EngineCookies.canNavigate(store) else {
                self.tab?.showConnectionFailure("Cookies are still being prepared. Reload to try again.")
                return
            }
            self.page.load(url)
        }
    }

    func reload(fromOrigin: Bool) {
        if let tab, let url = tab.address, !EngineCookies.canNavigate(tab.store) || page.url == nil {
            load(url)
        } else {
            page.reload(ignoringCache: fromOrigin)
        }
    }

    func stop() {
        pendingLoad?.cancel()
        pendingLoad = nil
        page.stopLoading()
    }

    func find(_ text: String, forward: Bool, matchCase: Bool) {
        let session = page.findSession
        if session.text != text || session.isCaseSensitive != matchCase {
            session.text = ""
            session.isCaseSensitive = matchCase
            session.text = text
        } else if forward {
            session.next()
        } else {
            session.previous()
        }
    }

    func clearFind() {
        page.findSession.text = ""
        lastFind = nil
    }

    func observe() {
        guard let tab else { return }
        withObservationTracking {
            tab.updateChromium(self)
            if let result = page.findResult, result != lastFind, result.isFinal,
               result.matchCount == 0 || result.activeMatchIndex > 0 {
                (tab.delegate as? Browser)?.chromiumFind(tab, result: result)
            }
            lastFind = page.findResult
        } onChange: { [weak self] in
            Task { @MainActor in self?.observe() }
        }
    }

    /// Pages asked to close and not yet closed by Chromium.
    private static var closing: [ChromiumPage] = []
    static func canKeep(_ old: NSView?, behind next: NSView?) -> Bool {
        guard let old = old as? CefWindowedPageView, next is CefWindowedPageView else { return false }
        return old.page?.state == .live && old.window != nil
    }

    static func reveal(_ view: NSView) {
        if view is CefWindowedPageView, view.isHidden { view.isHidden = false }
    }

    private var isClosing = false

    /// Where a page's view waits while Chromium closes the page: a window
    /// never shown.
    ///
    /// Chromium finishes closing a page once its own view is freed, and
    /// goes on handing that view out (`get_window_handle`) until the page
    /// has closed. CefKit asks for it only for a page with no view of ours
    /// in a window (CefLifecycleCoordinator, every page, on every window
    /// change), and read a freed view: the app crashed. Kept in a window,
    /// ours is asked instead. Holding Chromium's view instead kept the page
    /// from ever closing, and a quit waits for every page: the app never
    /// quit.
    static let closingWindow: NSWindow = {
        let window = NSWindow(contentRect: NSRect(x: -20_000, y: -20_000, width: 400, height: 300),
                              styleMask: .borderless, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.isExcludedFromWindowsMenu = true
        return window
    }()

    func close() {
        guard !isClosing else { return }
        isClosing = true
        pendingLoad?.cancel()
        tab = nil
        Self.closing.append(self)
        if page.state != .closed {
            view.removeFromSuperview()
            view.frame = Self.closingWindow.contentLayoutRect
            Self.closingWindow.contentView?.addSubview(view)
        }
        page.close(force: true)
        if page.state == .closed { released() }
        // Chromium never saying so: let go after a while anyway.
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self, self.isClosing else { return }
            self.released()
        }
    }

    private func released() {
        guard Self.closing.contains(where: { $0 === self }) else { return }
        view.page = nil
        view.removeFromSuperview()
        page.delegate = nil
        Self.closing.removeAll { $0 === self }
    }

    func pageDidClose(_ page: CefPage) {
        guard !isClosing else {
            DispatchQueue.main.async { [self] in released() }
            return
        }
        tab?.noisy = false
        tab?.showConnectionFailure("Chromium closed this page. Reopen it to try again.")
    }

    func pageDidCreate(_ page: CefPage) {
        guard let tab else { return }
        page.isAudioMuted = tab.muted
    }

    func page(_ page: CefPage, didFinishLoadWithStatus httpStatus: Int) {
        guard let tab, let url = page.url, SavannahEngine.supports(url), tab.failure == nil else { return }
        tab.updateChromium(self)
        tab.didCommit()
        tab.uncover()
        tab.applyRememberedZoom()
        guard let browser = tab.delegate as? Browser else { return }
        browser.history(of: tab).record(url, title: page.title)
        browser.writeSessionSoon()
        if browser.active === tab, browser.finding {
            clearFind()
            browser.look(forward: true)
        }
    }

    func page(_ page: CefPage, didFailLoad error: CefLoadError) {
        guard !error.isCancellation, let tab else { return }
        tab.noisy = false
        tab.failed(at: error.url)
        tab.showConnectionFailure(error.message)
        tab.uncover()
    }

    func page(_ page: CefPage, renderProcessDidTerminate reason: CefTerminationReason) {
        tab?.noisy = false
        tab?.showConnectionFailure("The Chromium page stopped responding. Reload to try again.")
    }

    /// The camera or the microphone, asked on Search's card (ChromiumCapture).
    func page(_ page: CefPage, decidePermissionFor request: CefPermissionRequest) async -> CefPermissionDecision {
        guard !isClosing, let tab else { return .deny }
        return await ChromiumCapture.decide(request, in: tab)
    }

    func page(_ page: CefPage, decidePolicyFor navigation: CefNavigationAction) -> CefNavigationDecision {
        guard navigation.isMainFrame else { return .allow }
        guard let url = navigation.url, SavannahEngine.supports(url) else { return .cancel }
        if tab?.failure != nil { tab?.failure = nil }
        return .allow
    }

    func page(_ page: CefPage, decideWindowOpenFor request: CefWindowOpenRequest) -> CefWindowOpenDecision {
        guard request.hasUserGesture, let url = request.targetURL, SavannahEngine.supports(url),
              let tab, let browser = tab.delegate as? Browser else { return .deny }
        switch request.disposition {
        case .currentTab: return .openInCurrentPage
        case .newBackgroundTab, .newForegroundTab, .newWindow, .newPopup, .singletonTab:
            browser.open(url, foreground: request.disposition != .newBackgroundTab, from: tab, link: true)
            return .handled
        default: return .deny
        }
    }

    func setZoom(_ scale: CGFloat) {
        page.zoomLevel = log(Double(scale)) / log(1.2)
    }

    func toggleInspector() {
        if page.isShowingDevTools { page.closeDevTools() } else { page.showDevTools() }
    }
}

/// Downloads use the initiating window's destination, even in a separate space.
@MainActor
private final class ChromiumProfilePolicy: CefProfileDelegate {
    static let shared = ChromiumProfilePolicy()

    func profile(_ profile: CefProfile, decideDestinationFor download: CefDownload) async -> CefDownloadDecision {
        if let tab = (download.page?.delegate as? ChromiumPage)?.tab,
           let file = SavannahDeveloper.destination(for: download, in: tab) { return .save(to: file) }
        guard let page = download.page, let host = page.delegate as? ChromiumPage,
              let browser = host.tab?.delegate as? Browser, !browser.prefs.asksWhereToSave else { return .ask }
        return .saveInFolder(browser.downloadsFolder)
    }
}

extension Browser {
    /// A compatibility copy keeps the original document and its history alive.
    func openWebKitCopy() {
        guard let source = active, source.chromium != nil, let url = source.address,
              SavannahEngine.supports(url) else { return }
        // Its sign-ins in WebKit first (EngineCookies).
        Task { @MainActor in
            await EngineCookies.syncNow(source.store)
            open(url, foreground: true, from: source, webKitOnly: true)
        }
    }
}

/// A WebKit cookie as Chromium keeps it (EngineCookies carries them).
@MainActor
enum ChromiumTransfer {
    /// The cookie as Chromium keeps it; nil for one gone stale. WebKit
    /// sends a cookie that names no SameSite with cross-site requests too,
    /// as `None`; Chromium would take none named as `Lax`, so a secure one
    /// says `None` outright and a sign-in embedded in another site still
    /// works.
    static func chromium(_ cookie: HTTPCookie) -> CefProfile.Cookie? {
        if let expires = cookie.expiresDate, expires <= Date() { return nil }
        let policy = (cookie.sameSitePolicy?.rawValue ?? "").lowercased()
        let sameSite: CefProfile.Cookie.SameSite =
            policy == "strict" ? .strict : policy == "lax" ? .lax
            : cookie.isSecure ? .none : .unspecified
        // A host cookie (WebKit writes its host without a leading dot) is
        // set with no domain, for its URL: given a domain, Chromium makes a
        // domain cookie of it, sent to subdomains, a second cookie of the
        // same name beside the site's own (Google then says cookies are
        // off), and refuses a `__Host-` one outright.
        return CefProfile.Cookie(name: cookie.name, value: cookie.value,
                                 domain: isHostCookie(cookie.domain) ? "" : cookie.domain,
                                 path: cookie.path.isEmpty ? "/" : cookie.path, isSecure: cookie.isSecure,
                                 isHTTPOnly: cookie.isHTTPOnly, expirationDate: cookie.expiresDate, sameSite: sameSite)
    }

    /// Whether a cookie's domain, as WebKit or Chromium write it, is a
    /// host's own: no leading dot.
    nonisolated static func isHostCookie(_ domain: String) -> Bool { !domain.hasPrefix(".") }

    /// The URL Chromium sets a WebKit cookie for: its host (or domain), by
    /// HTTPS when it is secure, and its path.
    nonisolated static func url(for cookie: HTTPCookie) -> URL? {
        let host = cookie.domain.hasPrefix(".") ? String(cookie.domain.dropFirst()) : cookie.domain
        guard !host.isEmpty else { return nil }
        var parts = URLComponents()
        parts.scheme = cookie.isSecure ? "https" : "http"
        parts.host = host
        parts.path = cookie.path.isEmpty ? "/" : (cookie.path.hasPrefix("/") ? cookie.path : "/" + cookie.path)
        return parts.url
    }
}
