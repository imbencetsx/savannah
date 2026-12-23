import AppKit
import CefKit

/// One explicitly approved local developer connection. Targets are Savannah
/// tab IDs. Chromium itself is never asked to enumerate other browser contexts.
@MainActor
final class SavannahDeveloper {
    typealias Object = [String: Any]
    static func blank(_ url: URL) -> Bool {
        url.absoluteString == "about:blank" || url.absoluteString.hasPrefix("about:blank#ardia-temp-")
    }
    static var openingBlank = false
    /// Your answer, shared with this client's other connections.
    private(set) var grant: SavannahGrant?
    /// The token of an earlier answer, as the client sent it in hello.
    let offered: String?
    private var watching: Timer?
    private var attached = [String: Attachment]()
    private var pending = [UUID: Task<Void, Never>]()
    private var stopped = false
    private var discover = false
    /// Where the next downloads of this connection's tabs go while the agent
    /// waits for one; nil leaves them to your own folder.
    private var savesTo: URL?

    private struct Weak { weak var developer: SavannahDeveloper? }
    private static var live = [Weak]()

    init(offered: String? = nil) {
        self.offered = offered
        Self.live = Self.live.filter { $0.developer != nil } + [Weak(developer: self)]
    }

    /// Allowed, by your click or by a token from it. What hello answers with.
    func began(_ session: AgentSession, with grant: SavannahGrant? = nil) -> Object {
        guard let browser = session.browser else { return [:] }
        let grant = grant ?? SavannahGrant(session.client, browser, seesTabs: session.consent.seesTabs)
        self.grant = grant
        return ["grant": grant.token]
    }

    @MainActor
    private final class Attachment {
        let tab: UUID
        let tools: CefDevTools
        var listeners = [Task<Void, Never>]()
        var domains = [String: Int]()
        init(_ id: UUID, _ tools: CefDevTools) { tab = id; self.tools = tools }
        func close() {
            for task in listeners { task.cancel() }
            for (domain, count) in domains where count > 0 {
                Task { [tools] in
                    for _ in 0..<count { _ = try? await tools.send(domain + ".disable") }
                }
            }
        }
    }

    func stop() {
        stopped = true
        savesTo = nil
        sender = nil
        watching?.invalidate()
        watching = nil
        for task in pending.values { task.cancel() }
        pending.removeAll()
        let left = Set(attached.values.map(\.tab))
        for item in attached.values { item.close() }
        attached.removeAll()
        for tab in left where !Self.live.contains(where: { $0.developer?.attached.values.contains { $0.tab == tab } == true }) {
            AgentDialog.abandon(tab)
        }
    }

    static func drives(_ tab: Tab) -> Bool {
        live.contains { $0.developer?.attached.values.contains { $0.tab == tab.id } == true }
    }

    /// A download of a tab an agent drives: told to it, and saved where it
    /// asked if it is waiting for one. Asked for here, tab by tab, since
    /// Chromium's own command would move every page's downloads.
    static func destination(for download: CefDownload, in tab: Tab) -> URL? {
        var file: URL?
        for developer in live.compactMap(\.developer) {
            guard let to = developer.took(download, tab), file == nil else { continue }
            file = to
        }
        return file
    }

    private var sender: ((Object) -> Void)?

    private func took(_ download: CefDownload, _ tab: Tab) -> URL? {
        guard !stopped, let send = sender, grant?.browser?.spaceID == grant?.space,
              let item = attached.values.first(where: { $0.tab == tab.id }) else { return nil }
        let guid = UUID().uuidString
        let file = savesTo?.appendingPathComponent(guid)
        let url = (download.url ?? download.originalURL)?.absoluteString ?? ""
        let name = download.suggestedFilename
        let watch = UUID()
        pending[watch] = Task { [weak self] in
            defer { self?.pending[watch] = nil }
            // The page a download belongs to is told by its frame.
            let tree = try? await item.tools.send("Page.getFrameTree")
            let object = tree.flatMap { try? JSONSerialization.jsonObject(with: $0.data) } as? Object
            let frame = ((object?["frameTree"] as? Object)?["frame"] as? Object)?["id"] as? String ?? ""
            send(["method": "Browser.downloadWillBegin",
                  "params": ["guid": guid, "url": url, "suggestedFilename": name, "frameId": frame]])
            while !Task.isCancelled {
                var state = "inProgress"
                switch download.state {
                case .completed: state = "completed"
                case .cancelled, .interrupted: state = "canceled"
                case .inProgress, .paused: break
                }
                send(["method": "Browser.downloadProgress",
                      "params": ["guid": guid, "state": state, "receivedBytes": download.receivedBytes,
                                 "totalBytes": download.expectedBytes ?? 0] as Object])
                if state != "inProgress" { return }
                try? await Task.sleep(for: .milliseconds(150))
            }
        }
        return file
    }

    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ reason: String) { description = reason }
    }

    private func allowed(_ tab: Tab, _ session: AgentSession) -> Bool {
        !stopped && session.consent.state == .allowed && session.browser?.spaceID == grant?.space
            && !tab.shy && !tab.bench && (session.consent.seesTabs || grant?.owned.contains(tab.id) == true)
    }

    func receive(_ request: Object, session: AgentSession, send: @escaping (Object) -> Void) {
        let token = UUID()
        sender = send
        var envelope = Object()
        for key in ["id", "n", "sessionId"] { envelope[key] = request[key] }
        guard pending.count < 256 else {
            envelope["error"] = ["code": -32000, "message": "Too many outstanding requests"]
            send(envelope)
            return
        }
        pending[token] = Task { [weak self, weak session] in
            guard let self, let session, !self.stopped, let grant = self.grant else { return }
            grant.used = Date()
            defer { self.pending[token] = nil }
            do {
                guard let browser = session.browser, browser.spaceID == grant.space, !browser.privateWindow else {
                    throw Failure("Return to the approved space or reconnect")
                }
                if request["do"] as? String == "control" {
                    envelope["result"] = try await self.control(request, session, SavannahControl(browser: browser, grant: grant), send)
                } else {
                    envelope["result"] = try await self.command(request, session, browser, send)
                }
            } catch let error as SavannahControl.Failure {
                envelope["error"] = ["code": error.code, "message": error.message]
            } catch where request["do"] as? String == "control" {
                envelope["error"] = ["code": "refused", "message": String(describing: error)]
            } catch {
                let cef = error as? CefDevToolsError
                envelope["error"] = ["code": cef?.code ?? -32000, "message": cef?.message ?? String(describing: error)]
            }
            if !self.stopped { send(envelope) }
        }
    }

    private func info(_ tab: Tab) -> Object {
        ["targetId": tab.id.uuidString, "type": "page", "title": tab.title,
         "url": tab.address?.absoluteString ?? "about:blank", "canAccessOpener": false,
         "attached": attached.values.contains { $0.tab == tab.id }]
    }

    private func command(_ request: Object, _ session: AgentSession, _ browser: Browser,
                         _ send: @escaping (Object) -> Void) async throws -> Object {
        let method = request["method"] as? String ?? ""
        let args = request["params"] as? Object ?? [:]
        let sid = request["sessionId"] as? String ?? ""
        let tabs = browser.tabs.filter { allowed($0, session) }
        guard SavannahEngine.running else { throw Failure("Enable Chromium in Savannah Settings and relaunch") }
        let pages = tabs.filter { $0.chromium != nil }
        let target = args["targetId"] as? String
        func page() throws -> Tab {
            guard let tab = pages.first(where: { target == nil ? $0.id == attached[sid]?.tab : $0.id.uuidString == target }) else {
                throw Failure("No such approved Chromium tab")
            }
            return tab
        }
        func event(_ name: String, _ params: Object) { send(["method": name, "params": params]) }
        switch method {
        case "Target.setDiscoverTargets":
            discover = args["discover"] as? Bool == true
            if discover { for tab in pages { event("Target.targetCreated", ["targetInfo": info(tab)]) } }
            return [:]
        case "Target.getTargets":
            return ["targetInfos": pages.map(info)]
        case "Target.getTargetInfo": return ["targetInfo": info(try page())]
        case "Target.createTarget":
            let raw = args["url"] as? String ?? ""
            guard let url = URL(string: raw.isEmpty ? "about:blank" : raw),
                  SavannahEngine.supports(url) || Self.blank(url) else { throw Failure("Expected a web URL") }
            Self.openingBlank = true
            defer { Self.openingBlank = false }
            let tab = browser.open(url, foreground: args["background"] as? Bool != true, atEnd: true)
            guard tab.chromium != nil else {
                browser.close(tab, wakingPins: false)
                throw Failure("This URL requires WebKit")
            }
            grant?.owned.insert(tab.id)
            if discover { event("Target.targetCreated", ["targetInfo": info(tab)]) }
            return ["targetId": tab.id.uuidString]
        case "Target.activateTarget":
            browser.select(try page())
            return [:]
        case "Target.closeTarget":
            let tab = try page()
            browser.close(tab, wakingPins: false)
            for (key, item) in attached where item.tab == tab.id {
                attached.removeValue(forKey: key)?.close()
                event("Target.detachedFromTarget", ["sessionId": key, "targetId": tab.id.uuidString])
            }
            if discover { event("Target.targetDestroyed", ["targetId": tab.id.uuidString]) }
            return ["success": true]
        case "Target.detachFromTarget":
            if let key = args["sessionId"] as? String { attached.removeValue(forKey: key)?.close() }
            return [:]
        case "Target.attachToTarget":
            let tab = try page()
            guard let tools = tab.chromium?.page.devTools, attached.count < 128 else { throw Failure("Cannot attach") }
            let key = UUID().uuidString
            // CefKit creates a windowed page only after mounting it. Keep the
            // background tab out of the way until the normal page host takes it.
            if let view = tab.chromium?.view, view.window == nil, let parent = browser.window?.contentView {
                view.frame = parent.bounds
                view.isHidden = true
                parent.addSubview(view, positioned: .below, relativeTo: nil)
            }
            let item = Attachment(tab.id, tools)
            attached[key] = item
            for name in Self.events {
                let stream = tools.events(name)
                item.listeners.append(Task { [weak self, weak session, weak tab] in
                    for await value in stream {
                        guard let self, let session, let tab, self.attached[key] != nil,
                              self.allowed(tab, session), tab.chromium?.page.devTools === tools,
                              session.browser?.tabs.contains(where: { $0 === tab }) == true,
                              let params = try? JSONSerialization.jsonObject(with: value.data) else { break }
                        send(["method": name, "params": params, "sessionId": key])
                    }
                })
            }
            event("Target.attachedToTarget", ["sessionId": key, "targetInfo": info(tab), "waitingForDebugger": false])
            return ["sessionId": key]
        case "Browser.getWindowForTarget", "Browser.getWindowBounds":
            let frame = browser.window?.frame ?? .zero
            return ["windowId": browser.window?.windowNumber ?? 0, "bounds": ["left": frame.minX, "top": frame.minY,
                    "width": frame.width, "height": frame.height, "windowState": "normal"] as Object]
        case "Browser.setDownloadBehavior":
            savesTo = nil
            guard args["behavior"] as? String == "allowAndName" else { return [:] }
            var folder: ObjCBool = false
            guard let path = args["downloadPath"] as? String, path.hasPrefix("/"),
                  FileManager.default.fileExists(atPath: path, isDirectory: &folder), folder.boolValue else {
                throw Failure("The folder to download into doesn't exist")
            }
            savesTo = URL(fileURLWithPath: path, isDirectory: true)
            return [:]
        case "Page.bringToFront":
            browser.select(try page())
            return [:]
        default: break
        }
        let domain = String(method.prefix { $0 != "." })
        // Said the way the engine knows, so that it explains itself.
        guard domain != "Browser" else {
            throw Failure("savannah: \(method) on the browser target isn't allowed for the savannah command")
        }
        guard Self.domains.contains(domain), !method.contains(".crash"), method != "Page.close",
              method != "Page.setDownloadBehavior" else {
            throw Failure("Unsupported Savannah command: \(method)")
        }
        if method == "Page.navigate", let raw = args["url"] as? String,
           raw != "about:blank", URL(string: raw).map(SavannahEngine.supports) != true { throw Failure("Expected a web URL") }
        guard let item = attached[sid], let tab = pages.first(where: { $0.id == item.tab }),
              tab.chromium?.page.devTools === item.tools else { throw Failure("Detached Chromium session") }
        if method == "Page.handleJavaScriptDialog" {
            guard await AgentDialog.reply(tab.id, accept: args["accept"] as? Bool == true, text: args["promptText"] as? String) else {
                throw Failure("No dialog is showing")
            }
            return [:]
        }
        if method == domain + ".disable", item.domains[domain, default: 0] == 0 { return [:] }
        let value = try await item.tools.send(method, CefJSON(foundationValue: args))
        if method == domain + ".enable" {
            if attached[sid] == nil { _ = try? await item.tools.send(domain + ".disable") }
            else { item.domains[domain, default: 0] += 1 }
        } else if method == domain + ".disable" { item.domains[domain, default: 0] -= 1 }
        return try JSONSerialization.jsonObject(with: value.data) as? Object ?? [:]
    }

    private static let domains = Set("Page Runtime DOM DOMSnapshot DOMStorage Network Fetch Input Accessibility CSS Debugger Profiler Performance PerformanceTimeline Emulation Overlay Log Audits Animation Security IO Media Tracing LayerTree Memory IndexedDB CacheStorage WebAudio HeapProfiler".split(separator: " ").map(String.init))
    private static let events = """
    Inspector.detached
    Inspector.targetCrashed
    Inspector.targetReloadedAfterCrash
    Page.lifecycleEvent
    Page.frameAttached
    Page.frameNavigated
    Page.navigatedWithinDocument
    Page.loadEventFired
    Page.domContentEventFired
    Page.javascriptDialogOpening
    Page.javascriptDialogClosed
    Page.frameDetached
    Page.screencastFrame
    Input.dragIntercepted
    Runtime.consoleAPICalled
    Runtime.exceptionThrown
    Runtime.executionContextsCleared
    Runtime.executionContextDestroyed
    Runtime.bindingCalled
    Network.requestWillBeSent
    Network.responseReceived
    Network.loadingFinished
    Network.loadingFailed
    Network.dataReceived
    Fetch.requestPaused
    Fetch.authRequired
    Tracing.dataCollected
    Tracing.tracingComplete
    Audits.issueAdded
    Debugger.scriptParsed
    Debugger.paused
    CSS.styleSheetAdded
    """.split(separator: "\n").map(String.init)

    /// The browser itself: windows, tabs, groups, commands (SavannahControl).
    /// Events are what changed since the last look, a few times a second,
    /// and only while somebody listens.
    private func control(_ request: Object, _ session: AgentSession, _ control: SavannahControl,
                         _ send: @escaping (Object) -> Void) async throws -> Any {
        let params = request["params"] as? Object ?? [:]
        let method = request["method"] as? String ?? ""
        guard method == "subscribe" else { return try await control.answer(method, params) }
        guard control.grant.seesTabs else { return try await control.answer(method, params) }
        let wanted = Set(params["events"] as? [String] ?? ["*"])
        let unknown = wanted.subtracting(SavannahControl.events).subtracting(["*"])
        guard unknown.isEmpty else {
            throw SavannahControl.Failure("bad_request", "Savannah doesn't send \(unknown.sorted().joined(separator: ", ")); it sends "
                + SavannahControl.events.joined(separator: ", "))
        }
        let full = params["fullUrls"] as? Bool == true
        var last = control.glance()
        watching?.invalidate()
        watching = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self, weak session] _ in
            MainActor.assumeIsolated {
                guard let self, let session, !self.stopped, session.consent.state == .allowed else { return }
                // In another space: nothing of it is told, and nothing here
                // counts as closed.
                guard control.browser.isOpen, control.browser.spaceID == control.grant.space else { return }
                control.grant.used = Date()
                let now = control.glance()
                for event in control.changes(from: last, to: now, full: full)
                where wanted.contains("*") || wanted.contains(event["event"] as? String ?? "") { send(event) }
                last = now
            }
        }
        return ["events": wanted.contains("*") ? SavannahControl.events : wanted.sorted()]
    }
}
