import AppKit
import WebKit
import CefKit
import CefChromium

// [savannah] Savannah's own bench commands, for its probes (Tests/savannah):
// Spoof Mode, Unload Tab, a connection warning and Glass tuning. Bench's
// `handle` hands each command here first, from one tagged line; false means
// it is Search's.
@MainActor
enum SavannahBench {
    /// A test run asked to be seen (SEARCH_PROBE_SHOWN=1): its window may
    /// stay on the screen, to be looked at as it is drawn, Liquid Glass
    /// included, which no picture taken off the screen can show. Only in
    /// a test run, which has a world of its own.
    /// The menu popmenu put up.
    private static var popped: NSMenu?

    static var shown: Bool {
        Store.testing && ProcessInfo.processInfo.environment["SEARCH_PROBE_SHOWN"] == "1"
    }

    static func handles(_ verb: String, _ request: [String: Any], _ browser: Browser,
                        _ answer: @escaping ([String: Any]) -> Void,
                        find: ([String: Any], Browser) -> Tab?,
                        missing: ([String: Any]) -> [String: Any]) -> Bool {
        switch verb {
        case "engine" where Store.testing:
            switch request["action"] as? String {
            case "back": browser.back()
            case "forward": browser.forward()
            case "reload": browser.reload()
            case "webkit": browser.openWebKitCopy()
            case "clearsites":
                browser.clearSites { answer(["cleared": true]) }
                return true
            case "zoom": browser.zoom(by: 1.1)
            case "dblclick":
                // A double-click at x, y of the page's view, from its top
                // left, sent through the window as AppKit's own mouse events,
                // so the page takes it as a person's.
                guard let view = browser.active?.chromium?.view, let window = view.window,
                      let x = request["x"] as? Double, let y = request["y"] as? Double else { break }
                let local = NSPoint(x: x, y: view.isFlipped ? y : view.bounds.height - y)
                let point = view.convert(local, to: nil)
                for (type, clicks) in [(NSEvent.EventType.leftMouseDown, 1), (.leftMouseUp, 1), (.leftMouseDown, 2), (.leftMouseUp, 2)] {
                    if let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
                                                      timestamp: ProcessInfo.processInfo.systemUptime,
                                                      windowNumber: window.windowNumber, context: nil,
                                                      eventNumber: 0, clickCount: clicks, pressure: type == .leftMouseDown ? 1 : 0) {
                        window.sendEvent(event)
                    }
                }
            case "js":
                // What a script says in the page in front, as JSON's text.
                guard let page = browser.active?.chromium?.page, let script = request["script"] as? String else { break }
                Task { @MainActor in
                    do { answer(["result": String(describing: try await page.evaluateJavaScript(script))]) }
                    catch { answer(["result": "error: \(error)"]) }
                }
                return true
            case "exthost":
                // A script in the extensions helper's page for this tab's profile.
                guard let host = browser.active?.chromium, let page = ChromiumExtensions.hostPage(for: host) else { answer(["error": "no helper"]); return true }
                let script = request["script"] as? String ?? "location.href"
                Task { @MainActor in
                    let result: String
                    do { result = String(describing: try await page.evaluateJavaScript(script)) }
                    catch { result = "error: \(error)" }
                    answer(["result": result])
                }
                return true
            case "extpopup":
                // The extension popup or side panel up over a Chromium tab:
                // its address, and what a script there says.
                guard let popup = ChromiumExtensionPopup.current else { answer(["open": false]); return true }
                let script = request["script"] as? String ?? "location.href"
                Task { @MainActor in
                    let result: String
                    do { result = String(describing: try await popup.page.evaluateJavaScript(script)) }
                    catch { result = "error: \(error)" }
                    answer(["open": true, "url": popup.page.url?.absoluteString ?? "", "result": result,
                            "painted": popup.view.offscreenSnapshot() != nil])
                }
                return true
            case "extpage":
                // An extension's page (its popup) opened in Chromium beside
                // the page in front, as its toolbar button opens it: what a
                // script there says once it has loaded.
                guard let host = browser.active?.chromium, let url = (request["url"] as? String).flatMap(URL.init(string:)),
                      let script = request["script"] as? String else { break }
                Task { @MainActor in
                    let popup = ChromiumExtensionPopup(url: url, for: host)
                    popup.show(in: browser)
                    try? await Task.sleep(for: .seconds(request["wait"] as? Double ?? 2))
                    let result: String
                    do { result = String(describing: try await popup.page.evaluateJavaScript(script)) }
                    catch { result = "error: \(error)" }
                    popup.close()
                    answer(["result": result])
                }
                return true
            case "extensions":
                // Chromium's extensions in the page in front's profile.
                guard let page = browser.active?.chromium?.page else { break }
                Task { @MainActor in
                    do {
                        let list = try await page.profile.extensions.refresh()
                        answer(["extensions": list.map { ["id": $0.id.rawValue, "name": $0.name, "enabled": $0.isEnabled,
                                                          "popup": $0.action?.popupURL?.absoluteString ?? ""] },
                                "pending": page.profile.extensions.pendingInstallations.map(\.rawValue)])
                    } catch { answer(["error": "\(error)"]) }
                }
                return true
            case "cookies":
                // Chromium's cookies for the page in front's profile.
                guard let page = browser.active?.chromium?.page else { break }
                Task { @MainActor in
                    let cookies = (try? await page.profile.cookies()) ?? []
                    answer(["cookies": cookies.map { ["name": $0.name, "value": $0.value, "domain": $0.domain] }])
                }
                return true
            case "webkitcookies":
                // The cookies of the WebKit store the page in front would use.
                guard let tab = browser.active else { break }
                Task { @MainActor in
                    let cookies = await tab.store.httpCookieStore.allCookies()
                    answer(["cookies": cookies.map { ["name": $0.name, "value": $0.value, "domain": $0.domain,
                                                      "session": $0.isSessionOnly] }])
                }
                return true
            case "setwebkitcookie":
                // A cookie in the WebKit store the page in front would use;
                // "expired": true takes it away, as a sign-out does.
                guard let tab = browser.active, let name = request["name"] as? String,
                      let value = request["value"] as? String, let domain = request["domain"] as? String,
                      let cookie = HTTPCookie(properties: [.name: name, .value: value, .domain: domain, .path: "/",
                                                           .expires: Date().addingTimeInterval(request["expired"] as? Bool == true ? -60 : 86_400)])
                else { break }
                Task { @MainActor in
                    await tab.store.httpCookieStore.setCookie(cookie)
                    answer(["set": true])
                }
                return true
            default: break
            }
            let tab = browser.active
            let button = tab?.chromium?.view.subviews.lazy.compactMap { $0 as? SelectionSearch.ButtonHost }.first
            answer(["running": SavannahEngine.running, "chromium": tab?.chromium != nil,
                    "selectionButton": button != nil, "selectionText": button?.rootView.text ?? "",
                    "mounted": tab?.chromium?.view.window != nil && tab?.chromium?.view.isHiddenOrHasHiddenAncestor == false,
                    "hiddenHosts": browser.tabs.compactMap { $0.chromium?.view }.filter { $0.window != nil && $0.isHidden }.count,
                    "zoom": tab?.zoom ?? 1,
                    "canGoBack": tab?.canGoBack ?? false, "canGoForward": tab?.canGoForward ?? false,
                    // Every page Chromium still has: a quit waits for all to close.
                    "pages": CefRuntime.shared.pages.map { "\($0.state) \($0.isDiscarded ? "discarded " : "")\($0.url?.absoluteString ?? "")" }])

        case "announce":
            // The line at the bottom, saying "text", to see how it is drawn
            // (ToastGlass). A test run's only.
            guard Store.testing else { answer(["error": "announce only works on a --test run"]); return true }
            browser.announce(request["text"] as? String ?? "Image copied")
            answer([:])

        case "recentdownloads":
            // The downloads button pressed, and where its card stands
            // (RecentDownloads); "keep": files listed as if downloaded.
            // Test runs only.
            guard Store.testing else { answer(["error": "recentdownloads is for test runs"]); return true }
            for path in (request["keep"] as? [String] ?? []).reversed() {
                browser.loot.add(Keep(name: (path as NSString).lastPathComponent, from: request["from"] as? String ?? "", path: path, date: Date()))
            }
            if request["press"] as? Bool == true { browser.showDownloads(toggles: true) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                let card = RecentDownloads.frame, button = RecentDownloads.button
                answer(["up": RecentDownloads.isUp(in: browser), "hanging": browser.downloadsHanging,
                        "card": [card.minX, card.minY, card.width, card.height],
                        "button": [button.minX, button.minY, button.width, button.height]])
            }

        case "hovercard":
            // Ardia's tab hover card up for a tab at once (test runs only).
            guard Store.testing else { answer(["error": "hovercard is for test runs"]); return true }
            guard let tab = find(request, browser) else { answer(missing(request)); return true }
            TabHoverCard.benchShow(tab, in: browser, answer: answer)

        case "popmenu":
            // A right-click's menu at X Y of the window (from its top left),
            // shown on the screen as a click shows it, for a run asked to be
            // seen to picture (MenuIcons); "close": the one up, put away.
            guard shown else { answer(["error": "popmenu is for a run asked to be seen"]); return true }
            if request["close"] as? Bool == true {
                popped?.cancelTracking()
                popped = nil
                answer([:])
                return true
            }
            guard let window = browser.window, let frame = window.contentView?.superview,
                  let x = request["x"] as? Double, let y = request["y"] as? Double
            else { answer(["error": "popmenu needs an x and a y"]); return true }
            let point = NSPoint(x: x, y: Double(window.frame.height) - y)
            DragStrip.probingRightClick = true
            let hit = frame.hitTest(frame.convert(point, from: nil))
            DragStrip.probingRightClick = false
            guard let hit, let event = NSEvent.mouseEvent(
                with: .rightMouseDown, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1),
                let menu = hit.menu(for: event)
            else { answer(["error": "no menu there"]); return true }
            popped = menu
            DispatchQueue.main.async { NSMenu.popUpContextMenu(menu, with: event, for: hit) }
            // Put away by itself in a while, should "close" not reach it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 6) { menu.cancelTracking() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                answer(["heard": MenuIcons.heard, "items": menu.items.filter { !$0.isSeparatorItem }.map { [$0.title, $0.image != nil] }])
            }

        case "glasstint":
            // The tab you're on: its favicon's colour, as the glass takes it
            // (FaviconTint), and whether the column is on glass.
            let tab = browser.active
            let colour = tab?.icon.flatMap(FaviconTint.measure)
            answer(["pinned": tab?.pin != nil, "listed": tab?.listed ?? false, "icon": tab?.icon != nil,
                    "colour": colour.map { "\($0.redComponent) \($0.greenComponent) \($0.blueComponent)" } ?? "",
                    "sideGlass": SideGlass.on(browser.prefs), "liquidPins": browser.prefs.liquidPins])

        case "newtabmenu", "spacecolour":
            // The Clean look's New Tab menu, or the space's colour picker,
            // opened at X Y of the window (from its top left), for a run
            // asked to be seen to picture; popmenu "close" puts the menu away.
            guard shown else { answer(["error": "\(verb) is for a run asked to be seen"]); return true }
            guard let window = browser.window, let x = request["x"] as? Double, let y = request["y"] as? Double
            else { answer(["error": "\(verb) needs an x and a y"]); return true }
            let point = window.convertPoint(toScreen: NSPoint(x: x, y: Double(window.frame.height) - y))
            answer([:])
            DispatchQueue.main.async {
                if verb == "spacecolour" {
                    SpaceLookPopover.anchor = point
                    SpaceLookPopover.show(for: browser)
                } else {
                    let menu = CleanNewTabMenu.menu(for: browser)
                    popped = menu
                    menu.popUp(positioning: nil, at: NSPoint(x: point.x - menu.size.width, y: point.y), in: nil)
                }
            }

        case "windowshot":
            // The window in front, as its views draw it, to a PNG at "path"
            // (test runs only): for a look at what can't be filmed.
            guard Store.testing, let path = request["path"] as? String,
                  let view = browser.window?.contentView?.superview ?? browser.window?.contentView,
                  let picture = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
                answer(["error": "windowshot needs a test run, a path and a window"]); return true
            }
            view.cacheDisplay(in: view.bounds, to: picture)
            do {
                try picture.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
                answer(["path": path])
            } catch { answer(["error": "\(error)"]) }
            return true
        case "welcomepage":
            // The welcome shown at page N, for a run asked to be seen to
            // picture it; "close": put away.
            guard Store.testing else { answer(["error": "welcomepage is for test runs"]); return true }
            browser.welcoming = false
            if request["close"] as? Bool == true { WelcomeClean.startPage = 0; answer([:]); return true }
            WelcomeClean.startPage = request["page"] as? Int ?? 0
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { browser.welcoming = true; answer(["page": WelcomeClean.startPage]) }

        case "unload": 
            guard Store.testing else { answer(["error": "unload is for test runs"]); return true }
            guard let tab = find(request, browser) else { answer(missing(request)); return true }
            browser.unload(tab) { said in answer(["said": said, "asleep": tab.asleep, "unloaded": tab.manuallyUnloaded]) }

        case "connectionfailure":
            guard Store.testing else { answer(["error": "connectionfailure is for test runs"]); return true }
            guard let tab = find(request, browser) else { answer(missing(request)); return true }
            let warning = tab.connectionWarning
            let kind: String
            switch warning {
            case .certificate: kind = "certificate"
            case .http: kind = "http"
            case nil: kind = ""
            }
            if request["proceed"] as? Bool == true {
                tab.proceedPastConnectionFailure(warning, at: tab.failedAt)
            }
            answer(["failure": tab.failure ?? "", "warning": kind])

        case "spoof": 
            // Spoof Mode (Spoof.swift): {"site": HOST, "on": BOOL, "subdomains": BOOL}
            // turns it on or off for a website (its tabs reload, as the switch
            // does); {"settings": {...}} merges feature switches and identity.
            // Answers with the websites and the settings as they now stand.
            let store = SpoofStore.shared
            // "id" with "occlusion": false — test runs only: the tab's page
            // counts as on screen in a hidden probe (after `pages on`), so
            // it draws frames as a page in a visible window does.
            if Store.testing, request["occlusion"] as? Bool == false, let tab = find(request, browser) {
                NativePiP.setOcclusionDetection(tab.web, enabled: false)
            }
            // "share": "browser" or "monitor" — test runs only: the share
            // sheet answers itself with this tab, reported as that surface;
            // "none" puts the sheet back.
            if Store.testing, let surface = request["share"] as? String {
                ShareConsent.automaticAnswer = surface == "none" ? nil : ShareChoice(display: nil, surface: surface)
            }
            // Stay active (SpoofPresence), test runs only: "nudgeEvery" (ms)
            // for the page's own moves from its next script, and "nudge":
            // true for the app's real move into the tab now.
            if Store.testing, let every = request["nudgeEvery"] as? Int { SpoofPresence.scriptEvery = max(200, every) }
            var nudged: Bool?
            var nudgedKey: Bool?
            if Store.testing, request["nudge"] as? Bool == true, let web = find(request, browser)?.built {
                nudged = SpoofPresence.nudge(web)
                nudgedKey = web.window?.isKeyWindow ?? false
            }
            if let host = request["site"] as? String {
                let on = request["on"] as? Bool ?? true
                if on {
                    store.add(SpoofSite(host: host, includeSubdomains: request["subdomains"] as? Bool ?? false))
                } else if let site = store.sites.first(where: { $0.host == host }) {
                    store.remove(site)
                }
            }
            if let changes = request["settings"] as? [String: Any],
               var current = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(store.settings))) as? [String: Any] {
                current.merge(changes) { $1 }
                if let data = try? JSONSerialization.data(withJSONObject: current),
                   let settings = try? JSONDecoder().decode(SpoofSettings.self, from: data) {
                    store.settings = settings
                }
            }
            let settings = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(store.settings))) ?? [:]
            let sharing = SpoofStore.openTabs().filter { $0.spoof.sharing.isSharing }.map { String($0.id.uuidString.prefix(8)).lowercased() }
            let locked = SpoofStore.openTabs().compactMap { tab -> [String: Any]? in
                guard let web = tab.built, web.spoofLocked else { return nil }
                return ["id": String(tab.id.uuidString.prefix(8)).lowercased(), "zoom": Double(web.pageZoom),
                        "frame": [web.frame.minX, web.frame.minY, web.frame.width, web.frame.height].map(Double.init),
                        "space": web.superview.map { [Double($0.bounds.width), Double($0.bounds.height)] } ?? [],
                        "size": [Double(web.lockedSize.width), Double(web.lockedSize.height)]]
            }
            answer(["sharing": sharing, "locked": locked, "nudged": nudged as Any, "key": nudgedKey as Any,
                    "sites": store.sites.map { ["host": $0.host, "subdomains": $0.includeSubdomains] },
                    "settings": settings, "userAgent": store.settings.identity?.userAgent ?? ""])

        case "glasstune": 
            // Glass tuning (GlassTune.swift): the window's glass panes, with
            // each one's backdrop blur and saturation as it is drawn.
            // {"space": {knob: value, "tint": hex}} gives the space in front
            // its own tuning first; {"space": "settings"} gives it back.
            if request["space"] as? String == "settings" {
                SpaceGlass.shared.setTune(nil, for: browser.space.id)
            } else if let own = request["space"] as? [String: Any] {
                var tune = SpaceGlass.shared.tune(browser.space.id, browser.prefs)
                for knob in GlassKnob.allCases { if let value = own[knob.rawValue] as? Double { tune[knob] = value } }
                if let hex = own["tint"] as? String { tune.tint = hex }
                SpaceGlass.shared.setTune(tune, for: browser.space.id)
            }
            answer(["spaceTune": SpaceGlass.shared.hasOwnTune(browser.space.id),
                    "glass": GlassPanes.report(browser.window),
                    "window": browser.window?.contentView?.superview.map { GlassTuner.report($0) } ?? []])

        default:
            return false
        }
        return true
    }
}
