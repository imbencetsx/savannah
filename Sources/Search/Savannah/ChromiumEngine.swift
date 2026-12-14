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
            && BrowserProxy.shared.value.mode == .system && supports(url)
    }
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
    private var lastFind: CefPage.FindResult?

    init(tab: Tab, url: URL) {
        self.tab = tab
        var config = CefPage.Configuration()
        config.allowsBackForwardNavigationGestures = true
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
        page = CefPage(url: url, configuration: config)
        view = CefWindowedPageView(page: page)
        page.delegate = self
        page.profile.delegate = ChromiumProfilePolicy.shared
        // WebKit's sign-ins come over first: a page that started loading
        // before its store's cookies were in loads again once they are.
        let early = !ChromiumTransfer.done(from: tab.store)
        let transfer = ChromiumTransfer.bring(from: tab.store, into: page.profile)
        if early {
            Task { @MainActor [weak self] in
                let copied = await transfer.value
                guard copied > 0, let self, !self.isClosing, self.page.state == .live else { return }
                self.page.reload(ignoringCache: false)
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

    /// Pages asked to close and not yet closed by Chromium, kept with the
    /// view Chromium drew them in.
    private static var closing: [ChromiumPage] = []
    private var isClosing = false
    /// Chromium's own view for the page, held from the moment it is asked to
    /// close until Chromium says it has. Closing lets CefKit drop its last
    /// hold on it at once, while Chromium still hands it out for the page
    /// (`get_window_handle`): the next look at the page then read a freed
    /// view and crashed the app (CefLifecycleCoordinator, every page, on
    /// every window change).
    private var heldNativeView: NSView?

    func close() {
        guard !isClosing else { return }
        isClosing = true
        tab = nil
        heldNativeView = page.nativeView
        Self.closing.append(self)
        view.page = nil
        page.close(force: true)
        // Closed already (never created), or Chromium never says so: let go
        // once it is surely gone.
        if page.state == .closed { released() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in
            guard let self, self.isClosing, self.page.state == .closed else { return }
            self.released()
        }
    }

    private func released() {
        heldNativeView = nil
        page.delegate = nil
        Self.closing.removeAll { $0 === self }
    }

    func pageDidClose(_ page: CefPage) {
        guard !isClosing else {
            // Chromium has let go of the view itself: safe to drop it now.
            DispatchQueue.main.async { [self] in released() }
            return
        }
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
        tab.failed(at: error.url)
        tab.showConnectionFailure(error.message)
        tab.uncover()
    }

    func page(_ page: CefPage, renderProcessDidTerminate reason: CefTerminationReason) {
        tab?.showConnectionFailure("The Chromium page stopped responding. Reload to try again.")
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
        open(url, foreground: true, from: source, webKitOnly: true)
    }
}

/// WebKit's cookies, and with them its sign-ins, copied into Chromium: each
/// WebKit store into the Chromium profile its tabs use (the default one, or
/// a space's own), once a launch, as its first Chromium page opens. A cookie
/// Chromium already has (same name, domain and path) is left as Chromium
/// has it, so a sign-in made in Chromium is never undone by an older one.
@MainActor
enum ChromiumTransfer {
    private static var runs: [String: Task<Int, Never>] = [:]
    private static var finished: Set<String> = []

    private static func key(_ store: WKWebsiteDataStore) -> String {
        store.identifier?.uuidString ?? (store.isPersistent ? "default" : "private")
    }

    /// Whether `store`'s cookies are in already this launch.
    static func done(from store: WKWebsiteDataStore) -> Bool { finished.contains(key(store)) }

    /// Copies `store`'s cookies into `profile`, once a launch; the task
    /// answers how many were copied.
    static func bring(from store: WKWebsiteDataStore, into profile: CefProfile) -> Task<Int, Never> {
        let key = key(store)
        if let run = runs[key] { return run }
        let run = Task { @MainActor in
            defer { finished.insert(key) }
            guard store.isPersistent else { return 0 }
            let webkit = await store.httpCookieStore.allCookies()
            let have = Set(((try? await profile.cookies()) ?? []).map { same($0.name, $0.domain, $0.path) })
            var copied = 0
            for cookie in webkit where !have.contains(same(cookie.name, cookie.domain, cookie.path)) {
                guard let made = chromium(cookie) else { continue }
                if (try? await profile.setCookie(made)) != nil { copied += 1 }
            }
            return copied
        }
        runs[key] = run
        return run
    }

    private static func same(_ name: String, _ domain: String, _ path: String) -> String {
        "\(name)\u{1}\(domain.lowercased())\u{1}\(path.isEmpty ? "/" : path)"
    }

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
        return CefProfile.Cookie(name: cookie.name, value: cookie.value, domain: cookie.domain,
                                 path: cookie.path.isEmpty ? "/" : cookie.path, isSecure: cookie.isSecure,
                                 isHTTPOnly: cookie.isHTTPOnly, expirationDate: cookie.expiresDate, sameSite: sameSite)
    }
}
