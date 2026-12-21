import AppKit

/// A developer connection you allowed, and the ones that come after it: the
/// browse daemon and each one-shot command of the same client share your one
/// answer, by a token only that answer's connection was told. Gone with
/// Stop, with its window, or after an hour with nobody using it. Never on
/// disk here; the client keeps its token in a file only you can read.
@MainActor
final class SavannahGrant {
    static let life: TimeInterval = 3600
    private static var all: [String: SavannahGrant] = [:]

    let token = UUID().uuidString + UUID().uuidString
    let client: String
    let space: UUID
    let seesTabs: Bool
    private(set) weak var browser: Browser?
    /// Tabs its agent opened, whichever of its connections did.
    var owned = Set<UUID>()
    var used = Date()

    init(_ client: String, _ browser: Browser, seesTabs: Bool) {
        self.client = client
        self.browser = browser
        self.seesTabs = seesTabs
        space = browser.spaceID
        Self.all[token] = self
    }

    static func find(_ token: String?, client: String, space wanted: UUID?, now: Date = Date()) -> SavannahGrant? {
        all = all.filter { now.timeIntervalSince($0.value.used) < life && $0.value.browser?.isOpen == true }
        guard let token, let grant = all[token], grant.client == client,
              grant.browser?.spaceID == grant.space, wanted == nil || wanted == grant.space else { return nil }
        grant.used = now
        return grant
    }

    func revoke() { Self.all[token] = nil }
}

/// The browser itself for the `savannah` command: windows, tabs, groups,
/// commands, events, history and the look, in the words of Ardia's control
/// protocol so that its client (CLI/build-core.sh) speaks to Savannah. Only
/// after your answer to the developer question, only in the window and space
/// you gave it for, and never a private tab. Without "Control my tabs" it
/// has the tabs it opened and nothing else.
@MainActor
struct SavannahControl {
    typealias Object = [String: Any]

    struct Failure: Error {
        let code: String
        let message: String
        init(_ code: String, _ message: String) { self.code = code; self.message = message }
    }

    let browser: Browser
    let grant: SavannahGrant

    static let methods: [(name: String, changes: Bool, about: String, params: String)] = [
        ("methods", false, "What this browser answers", ""),
        ("windows", false, "The approved window and its tabs", ""),
        ("workspace", false, "The window's pins, groups and tabs, nested as in the sidebar", "window, profile"),
        ("commands", false, "Menu commands that run can run", ""),
        ("run", true, "Run a menu command in the window", "command, arg, window, tab"),
        ("apply", true, "Tab and group operations, in order, all checked first", "ops"),
        ("subscribe", false, "Send events as they happen on this connection", "events, fullUrls"),
        ("history", false, "Pages visited, newest first", "days, limit, domains"),
        ("pinned", false, "Pinned tabs", ""),
        ("settings", false, "The look and layout settings that can be set from here", "key"),
        ("set", true, "Change one of those settings, or put its default back with null", "key, value"),
    ]

    private var tabs: [Tab] {
        browser.tabs.filter { !$0.shy && !$0.bench && (grant.seesTabs || grant.owned.contains($0.id)) }
    }
    private var profile: String { Profiles.shared.profile(browser.profileID).name }
    private var window: Int { browser.window?.windowNumber ?? 0 }

    func answer(_ method: String, _ params: Object) async throws -> Any {
        let open = ["methods", "windows", "workspace", "commands", "apply"]
        guard Self.methods.contains(where: { $0.name == method }) else {
            throw Failure("unknown_method", "Savannah has no method \(method)")
        }
        guard grant.seesTabs || open.contains(method) else {
            throw Failure("refused", "Tick “Control my tabs, look and history” when Savannah asks. To be asked again, press Stop in Savannah first")
        }
        switch method {
        case "methods":
            return ["methods": Self.methods.map { m in
                ["name": m.name, "changes": m.changes, "description": m.about,
                 "params": ["type": "object", "properties": Dictionary(uniqueKeysWithValues: m.params.split(separator: ",").map {
                     ($0.trimmingCharacters(in: .whitespaces), Object())
                 })] as Object] as Object
            }]
        case "windows":
            return [["id": window, "kind": "normal", "focused": browser.window?.isKeyWindow == true,
                     "profile": browser.space.name, "profileName": place, "tabs": tabs.map(shown)] as Object]
        case "workspace": return workspace(params)
        case "commands":
            return Command.all.filter { Self.runs($0) }.map { ["id": $0.id, "title": $0.title] }
        case "run": return try run(params)
        case "apply": return await apply(params["ops"] as? [Object] ?? [])
        case "history": return history(params)
        case "pinned":
            return tabs.filter { $0.pin != nil }.map { tab -> Object in
                ["kind": tab.listed ? "pinned" : "favorite", "title": tab.name ?? tab.title, "url": Self.address(tab),
                 "pinned_url": tab.pin ?? "", "profile": place, "parked": false]
            }
        case "settings":
            let found = SavannahLook.all(browser.prefs)
            guard let key = params["key"] as? String else { return found }
            guard let one = found.first(where: { $0["key"] as? String == key }) else {
                throw Failure("bad_request", "No setting \(key) can be changed from here")
            }
            return one
        case "set":
            guard let key = params["key"] as? String else { throw Failure("bad_request", "Give a key") }
            if let reason = SavannahLook.set(key, params["value"] ?? NSNull(), browser.prefs) {
                throw Failure("bad_request", reason)
            }
            return SavannahLook.all(browser.prefs).first { $0["key"] as? String == key } ?? Object()
        default: throw Failure("unknown_method", "Savannah has no method \(method)")
        }
    }

    private var place: String { "\(profile) · \(browser.space.name)" }

    /// Never a name or password written into an address.
    static func address(_ tab: Tab, whole: Bool = true) -> String {
        guard let url = tab.address, var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return tab.address?.absoluteString ?? ""
        }
        parts.user = nil
        parts.password = nil
        if !whole { parts.query = nil; parts.fragment = nil }
        return parts.string ?? ""
    }

    private func shown(_ tab: Tab) -> Object {
        var out: Object = ["type": "tab", "id": tab.id.uuidString, "title": tab.name ?? tab.title, "url": Self.address(tab),
                           "active": tab === browser.active, "pinned": tab.pin != nil, "muted": tab.muted,
                           "asleep": tab.asleep, "engine": tab.chromium == nil ? "webkit" : "chromium"]
        if tab.pin != nil { out["pin"] = tab.listed ? "row" : "tile" }
        if let group = tab.groupID { out["group"] = group.uuidString }
        return out
    }

    /// Spaces.colours, in Ardia's words; its others go to the nearest.
    static let colours = ["neutral", "blue", "green", "orange", "red", "purple"]
    private static let near = ["none": 0, "grey": 0, "cyan": 1, "yellow": 3, "pink": 4]

    private func shown(_ group: TabGroup) -> Object {
        ["type": "group", "id": group.id.uuidString, "name": group.name, "label": group.name, "collapsed": group.collapsed,
         "pinned": false, "color": group.colour.flatMap { Self.colours.indices.contains($0) ? Self.colours[$0] : nil } ?? "neutral",
         "items": tabs.filter { $0.groupID == group.id && $0.pin == nil }.map(shown)]
    }

    private func workspace(_ params: Object) -> Object {
        let mine = tabs
        let groups = browser.tabGroups.filter { group in grant.seesTabs || mine.contains { $0.groupID == group.id } }
        let space: Object = [
            "profile": browser.space.name, "profileName": place, "shown": true,
            "topApps": mine.filter { $0.pin != nil && !$0.listed }.map(shown),
            "pinned": mine.filter { $0.pin != nil && $0.listed }.map(shown),
            "tabs": groups.map(shown) + mine.filter { tab in
                tab.pin == nil && !groups.contains { $0.id == tab.groupID }
            }.map(shown)
        ]
        return ["windows": [["id": window, "kind": "normal", "focused": browser.window?.isKeyWindow == true, "spaces": [space]] as Object]]
    }

    // MARK: commands

    /// Not what ends the agent's own leash, and not what throws your
    /// history and sites' data away.
    static func runs(_ command: Command) -> Bool {
        !["file.stopAgent", "history.clear", "history.clearData"].contains(command.id)
    }

    private func run(_ params: Object) throws -> Object {
        var name = params["command"] as? String ?? ""
        if let arg = params["arg"] as? String { name += "." + arg }
        // "newTab" for "file.newTab": the short word, when only one has it.
        let short = Command.all.filter { $0.id.split(separator: ".").last.map(String.init) == name }
        guard let command = Command.named(name) ?? (short.count == 1 ? short.first : nil), Self.runs(command) else {
            throw Failure("unknown_command", "unknown command \(name)")
        }
        if let id = params["tab"], tabs.first(where: { $0.id.uuidString == "\(id)" }) !== browser.active {
            throw Failure("bad_request", "Savannah's commands act on the tab in front; show it first with savannah tabs activate")
        }
        command.run(browser)
        return ["command": command.id]
    }

    private func history(_ params: Object) -> Any {
        let days = params["days"] as? Double ?? 1
        let limit = params["limit"] as? Int ?? 200
        let since = Date().addingTimeInterval(-86_400 * days)
        let stamp = ISO8601DateFormatter()
        stamp.timeZone = .current
        let rows = browser.history.everything().filter { $0.last > since }.sorted { $0.last > $1.last }
        func most<T>(_ list: [T]) -> [T] { limit > 0 ? Array(list.prefix(limit)) : list }
        guard params["domains"] as? Bool == true else {
            return most(rows).map { row -> Object in
                ["url": row.url.absoluteString, "title": row.title, "visits": row.count, "total_visits": row.count,
                 "last_visit": stamp.string(from: row.last), "profile": place]
            }
        }
        let sites = Dictionary(grouping: rows) { $0.url.host() ?? "" }
        let ranked = sites.map { host, pages in (host, pages, pages.reduce(0) { $0 + $1.count }) }.sorted { $0.2 > $1.2 }
        return most(ranked).map { host, pages, visits -> Object in
            ["domain": host, "visits": visits, "pages": pages.count, "last_visit": stamp.string(from: pages[0].last),
             "top_title": pages.max { $0.count < $1.count }?.title ?? "", "profile": place]
        }
    }

    // MARK: apply

    private func tab(_ id: Any?) throws -> Tab {
        let id = id.map { "\($0)" } ?? ""
        if let found = tabs.first(where: { $0.id.uuidString == id.uppercased() }) { return found }
        let near = id.count < 4 ? [] : tabs.filter { $0.id.uuidString.hasPrefix(id.uppercased()) }
        guard near.count == 1 else { throw Failure("no_tab", "no tab \(id) in the approved window and space (savannah tabs lists them)") }
        return near[0]
    }

    /// By id, or by its name.
    private func group(_ id: Any?) throws -> TabGroup {
        let id = id as? String ?? ""
        let found = browser.tabGroups.first { $0.id.uuidString == id.uppercased() }.map { [$0] }
            ?? browser.tabGroups.filter { $0.name.compare(id, options: .caseInsensitive) == .orderedSame }
        guard let one = found.first else { throw Failure("no_group", "no group \(id)") }
        guard found.count == 1 else {
            throw Failure("ambiguous", "two groups are named \(id): " + found.map(\.id.uuidString).joined(separator: ", "))
        }
        guard browser.tabs.filter({ $0.groupID == one.id }).allSatisfy({ tab in tabs.contains { $0 === tab } }) else {
            throw Failure("refused", "That group has tabs of yours. Tick “Control my tabs, look and history” when Savannah asks")
        }
        return one
    }

    private static func web(_ raw: Any?) throws -> URL {
        let text = raw as? String ?? ""
        let whole = text.contains("://") || text == "about:blank" ? text : "https://" + text
        guard let url = URL(string: whole), ["http", "https"].contains(url.scheme ?? ""), url.host() != nil else {
            throw Failure("bad_request", "Expected an http or https address, not \(text)")
        }
        return url
    }

    private static let known: [String: [String]] = [
        "open": ["urls", "group", "pin", "activate", "before", "after"],
        "tab.move": ["tabs", "group", "before", "after"], "tab.pin": ["tabs", "as"], "tab.unpin": ["tabs"],
        "tab.activate": ["tab"], "tab.mute": ["tabs"], "tab.unmute": ["tabs"], "tab.sleep": ["tabs"], "tab.wake": ["tabs"],
        "tab.close": ["tabs"], "tab.rename": ["tab", "title"],
        "group.create": ["tabs", "urls", "name", "color", "collapsed", "pinned", "before", "after"],
        "group.update": ["group", "name", "color", "collapsed"], "group.move": ["group", "before", "after"],
        "group.ungroup": ["group"], "group.close": ["group"], "group.delete": ["group"],
    ]

    /// What each operation names is looked for before any of them runs.
    private func check(_ op: Object) throws {
        let name = op["op"] as? String ?? ""
        guard let fields = Self.known[name] else { throw Failure("bad_request", "Savannah has no operation \(name)") }
        for key in op.keys where key != "op" && !fields.contains(key) {
            // A group's own look and window are Ardia's; Savannah's groups
            // have a name, a colour and a place.
            throw Failure("bad_request", "\(name) has no \(key) in Savannah")
        }
        if op["pinned"] as? Bool == true { throw Failure("bad_request", "Savannah's groups can't be pinned") }
        func later(_ value: Any?) -> Bool { (value as? String)?.hasPrefix("$") == true }
        for id in op["tabs"] as? [Any] ?? [] where !later(id) { _ = try tab(id) }
        if let id = op["tab"], !later(id) { _ = try tab(id) }
        if let id = op["group"], !(id is NSNull), !later(id) { _ = try group(id) }
        for url in op["urls"] as? [Any] ?? [] { _ = try Self.web(url) }
        if let colour = op["color"] as? String { _ = try Self.colour(colour) }
        if name == "group.create", (op["tabs"] as? [Any] ?? []).isEmpty, (op["urls"] as? [Any] ?? []).isEmpty {
            throw Failure("bad_request", "A group needs a tab or an address")
        }
    }

    private static func colour(_ name: String) throws -> Int {
        guard let index = colours.firstIndex(of: name) ?? near[name], Spaces.colours.indices.contains(index) else {
            throw Failure("bad_request", "colours: " + colours.joined(separator: ", "))
        }
        return index
    }

    private func apply(_ ops: [Object]) async -> Object {
        var results = [Object]()
        var failure: Failure?
        do {
            guard !ops.isEmpty, ops.count <= 200 else { throw Failure("bad_request", "Give 1 to 200 operations") }
            for op in ops { try check(op) }
            for op in ops {
                guard browser.isOpen, browser.spaceID == grant.space else {
                    throw Failure("stopped", "The approved space is no longer in its window")
                }
                results.append(try await perform(op, results))
            }
        } catch {
            failure = error as? Failure ?? Failure("failed", "\(error)")
        }
        var out: Object = ["ok": failure == nil, "applied": results.count, "results": results, "tabs": tabs.map(shown),
                           "groups": browser.tabGroups.filter { g in grant.seesTabs || tabs.contains { $0.groupID == g.id } }.map(shown)]
        if let failure { out["error"] = ["code": failure.code, "message": failure.message] }
        return out
    }

    private func perform(_ op: Object, _ before: [Object]) async throws -> Object {
        let name = op["op"] as? String ?? ""
        /// `$N`: what operation N made, its group or else its tabs.
        func made(_ value: Any) throws -> Object? {
            guard let text = value as? String, text.hasPrefix("$") else { return nil }
            guard let index = Int(text.dropFirst()), before.indices.contains(index) else {
                throw Failure("bad_request", "\(text) names no operation before this one")
            }
            return before[index]
        }
        func groupOf(_ value: Any?) throws -> TabGroup {
            if let value, let out = try made(value) { return try group(out["group"]) }
            return try group(value)
        }
        var picked = try (op["tabs"] as? [Any] ?? op["tab"].map { [$0] } ?? []).flatMap { value -> [Tab] in
            try made(value).map { try ($0["tabs"] as? [String] ?? []).map { try tab($0) } } ?? [tab(value)]
        }
        for raw in op["urls"] as? [Any] ?? [] {
            let made = browser.open(try Self.web(raw), foreground: false, atEnd: true)
            grant.owned.insert(made.id)
            picked.append(made)
        }
        var out: Object = ["op": name, "tabs": picked.map(\.id.uuidString)]
        func said(_ id: UUID) {
            out["group"] = id.uuidString
            out["label"] = browser.tabGroups.first { $0.id == id }?.name ?? out["label"] ?? ""
        }
        /// Beside another tab, and in its group.
        func place(_ moving: [Tab]) throws {
            guard let side = op["before"] ?? op["after"] else { return }
            var target = try tab(side)
            for (n, one) in moving.enumerated() where one !== target {
                browser.move(one, toGroup: target.groupID)
                let row = browser.tabs(in: target.groupID).filter { $0.pin == nil }
                guard let from = row.firstIndex(where: { $0 === one }), let to = row.firstIndex(where: { $0 === target }) else { continue }
                let first = op["before"] != nil && n == 0
                let slot = first ? (from < to ? to - 1 : to) : (from < to ? to : to + 1)
                browser.move(one, within: target.groupID, to: slot)
                target = one
            }
        }
        switch name {
        case "open":
            if let id = op["group"] {
                let group = try groupOf(id)
                for tab in picked { browser.move(tab, toGroup: group.id) }
            }
            if let pin = op["pin"] as? String { for tab in picked { browser.pin(tab, listed: pin == "row") } }
            try place(picked)
            if op["activate"] as? Bool == true, let last = picked.last { browser.select(last) }
        case "tab.move":
            if let id = op["group"] {
                let target = id is NSNull ? nil : try groupOf(id).id
                for tab in picked { browser.move(tab, toGroup: target) }
            }
            try place(picked)
        case "tab.pin":
            for tab in picked {
                browser.pin(tab, listed: op["as"] as? String == "row")
                guard tab.pin != nil else { throw Failure("failed", "“\(tab.title)” can't be pinned yet; its page may still be opening") }
            }
        case "tab.unpin": for tab in picked where tab.pin != nil { browser.unpin(tab) }
        case "tab.activate": picked.first.map { browser.select($0) }
        case "tab.mute", "tab.unmute":
            for tab in picked where tab.muted != (name == "tab.mute") { tab.toggleMute() }
        case "tab.sleep":
            var outcomes = [String: String]()
            for tab in picked {
                // Something typed there: left awake rather than a question put to you.
                outcomes[tab.id.uuidString] = await withCheckedContinuation { done in
                    var said = false
                    browser.sleep(tab, byHand: true) { if !said { said = true; done.resume(returning: $0) } }
                }
            }
            out["outcomes"] = outcomes
        case "tab.wake": for tab in picked { _ = tab.wake() }
        case "tab.close": for tab in picked { browser.close(tab, wakingPins: false) }
        case "tab.rename": picked.first?.name = (op["title"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        case "group.create":
            guard let first = picked.first else { throw Failure("bad_request", "A group needs a tab or an address") }
            let id = browser.addTabGroup(containing: first)
            browser.editingGroupID = nil
            guard browser.tabGroups.contains(where: { $0.id == id }) else { throw Failure("failed", "A pinned tab can't be in a group") }
            for tab in picked.dropFirst() { browser.move(tab, toGroup: id) }
            try change(id, op)
            try move(id, op)
            said(id)
        case "group.update":
            let id = try groupOf(op["group"]).id
            try change(id, op)
            said(id)
        case "group.move":
            let id = try groupOf(op["group"]).id
            try move(id, op)
            said(id)
        case "group.ungroup", "group.close", "group.delete":
            let id = try groupOf(op["group"]).id
            said(id)
            if name == "group.ungroup" { browser.removeTabGroup(id) } else { browser.closeTabGroup(id) }
        default: throw Failure("bad_request", "Savannah has no operation \(name)")
        }
        return out
    }

    private func change(_ id: UUID, _ op: Object) throws {
        if let name = op["name"] as? String { browser.renameTabGroup(id, to: name) }
        if let colour = op["color"] as? String { browser.setTabGroupColour(id, to: try Self.colour(colour)) }
        if let fold = op["collapsed"] as? Bool, browser.tabGroups.first(where: { $0.id == id })?.collapsed != fold {
            browser.toggleTabGroup(id)
        }
    }

    private func move(_ id: UUID, _ op: Object) throws {
        guard let side = op["before"] ?? op["after"] else { return }
        let target = try group(side).id
        guard let from = browser.tabGroups.firstIndex(where: { $0.id == id }),
              let to = browser.tabGroups.firstIndex(where: { $0.id == target }), from != to else { return }
        let first = op["before"] != nil
        browser.moveTabGroup(id, to: first ? (from < to ? to - 1 : to) : (from < to ? to : to + 1))
    }

    // MARK: events

    static let events = ["tab.opened", "tab.closed", "tab.activated", "tab.navigated", "tab.moved", "pin.added", "pin.removed",
                         "window.focused", "settings.changed"]

    /// What the window looks like, to say what changed since.
    struct Glance {
        struct Seen: Equatable { let id: UUID, url: String, full: String, title: String, pinned: Bool, group: UUID? }
        var tabs = [Seen]()
        var active: UUID?
        var key = false
        var look = [String: String]()
    }

    func glance() -> Glance {
        Glance(tabs: tabs.map { .init(id: $0.id, url: Self.address($0, whole: false), full: Self.address($0), title: $0.title,
                                     pinned: $0.pin != nil, group: $0.groupID) },
               active: browser.active.flatMap { front in tabs.contains { $0 === front } ? front.id : nil },
               key: browser.window?.isKeyWindow == true,
               look: Dictionary(uniqueKeysWithValues: SavannahLook.all(browser.prefs).map { ($0["key"] as? String ?? "", "\($0["value"] ?? "")") }))
    }

    func changes(from old: Glance, to new: Glance, full: Bool) -> [Object] {
        var out = [Object]()
        func say(_ name: String, _ data: Object) {
            var data = data
            data["windowId"] = window
            data["profile"] = place
            out.append(["event": name, "time": Int(Date().timeIntervalSince1970 * 1000), "data": data])
        }
        func about(_ tab: Glance.Seen) -> Object {
            ["tabId": tab.id.uuidString, "url": full ? tab.full : tab.url, "title": tab.title]
        }
        let was = Dictionary(uniqueKeysWithValues: old.tabs.map { ($0.id, $0) })
        let now = Set(new.tabs.map(\.id))
        for tab in old.tabs where !now.contains(tab.id) { say("tab.closed", about(tab)) }
        for tab in new.tabs {
            guard let before = was[tab.id] else { say("tab.opened", about(tab)); continue }
            if before.full != tab.full { say("tab.navigated", about(tab)) }
            if before.pinned != tab.pinned { say(tab.pinned ? "pin.added" : "pin.removed", about(tab)) }
            if before.group != tab.group { say("tab.moved", about(tab)) }
        }
        if let active = new.active, active != old.active, let tab = new.tabs.first(where: { $0.id == active }) {
            say("tab.activated", about(tab))
        }
        if new.key, !old.key { say("window.focused", [:]) }
        let keys = new.look.filter { old.look[$0.key] != $0.value }.keys.sorted()
        if !keys.isEmpty { say("settings.changed", ["keys": keys]) }
        return out
    }
}

/// The settings `savannah config` may change: the look and the layout, all
/// among the ones Search itself takes from outside while it runs
/// (Preferences.reread). Privacy, security, passwords, extensions and agent
/// access stay behind their switches in Settings.
@MainActor
enum SavannahLook {
    private static let choices: [(key: String, values: [String], get: (Preferences) -> String)] = [
        ("look", Look.allCases.map(\.rawValue), { $0.look.rawValue }),
        ("home.theme", HomeTheme.allCases.map(\.rawValue).filter { $0 != "custom" }, { $0.homeTheme.rawValue }),
        ("sidebar.position", SidebarPosition.allCases.map(\.rawValue), { $0.sidePosition.rawValue }),
        ("address.width", AddressWidth.allCases.map(\.rawValue), { $0.addressWidth.rawValue }),
        ("address.place", AddressPlace.allCases.map(\.rawValue), { $0.addressPlace.rawValue }),
        ("window.glass.style", GlassStyle.allCases.map(\.rawValue), { $0.glassStyle.rawValue }),
        ("glyph", Glyph.allCases.map(\.rawValue), { $0.glyph.rawValue }),
    ]
    private static let switches: [(key: String, get: (Preferences) -> Bool)] = [
        ("sidebar", { $0.sidebar }), ("sidebar.hides", { $0.sideHides }), ("sidebar.roomy", { $0.roomyTabs }),
        ("sidebar.floating", { $0.floatingColumn }), ("sidebar.icons", { $0.sideIcons }),
        ("toolbar.left", { $0.navigationLeft }), ("tabs.compact", { $0.compactStrip }),
        ("tabs.liquid", { $0.liquidTabs }), ("tabs.liquid.pins", { $0.liquidPins }), ("tabs.shortcuts", { $0.showsTabShortcuts }),
        ("layout.cards", { $0.cards }), ("window.glass", { $0.glass }), ("address.shown", { $0.addressLine }),
        ("address.siteOnly", { $0.siteOnlyAddress }), ("scrollbars.fade", { $0.scrollbarsFade }),
        ("bookmarks.bar", { $0.bookmarksBar }), ("bookmarks.side", { $0.bookmarksInSidebar }),
        ("downloads.button", { $0.alwaysShowsDownloads }), ("home.theme.behindSidebar", { $0.homeThemeBehindSidebar }),
        ("arcMode", { $0.arcMode }), ("cleanLook", { $0.cleanLook }),
    ]
    private static let numbers: [(key: String, range: ClosedRange<Double>, get: (Preferences) -> Double)] = [
        ("sidebar.width", Double(Metrics.sideMin)...Double(Metrics.sideMax), { Double($0.sideWidth) }),
        ("window.glass.grain", 0...1, { $0.glassGrain }), ("window.glass.clear", 0...1, { $0.glassClear }),
    ]

    static func all(_ prefs: Preferences) -> [[String: Any]] {
        choices.map { ["key": $0.key, "value": $0.get(prefs), "values": $0.values] }
            + switches.map { ["key": $0.key, "value": $0.get(prefs), "values": ["true", "false"]] }
            + numbers.map { ["key": $0.key, "value": $0.get(prefs), "values": ["\($0.range.lowerBound) to \($0.range.upperBound)"]] }
    }

    /// Nil once set, or why not.
    static func set(_ key: String, _ value: Any, _ prefs: Preferences) -> String? {
        let store = Store.settings
        if key == "arcMode" || key == "cleanLook" {
            guard let on = value as? Bool else { return "\(key) takes true or false" }
            // Both put the layout they change back when they go off.
            if key == "arcMode", on != prefs.arcMode { prefs.setArcMode(on) }
            if key == "cleanLook", on != prefs.cleanLook { prefs.setCleanLook(on) }
            return nil
        }
        if let one = choices.first(where: { $0.key == key }) {
            guard value is NSNull || one.values.contains(value as? String ?? "") else {
                return "\(key) takes " + one.values.joined(separator: ", ")
            }
        } else if switches.contains(where: { $0.key == key }) {
            guard value is NSNull || value is Bool else { return "\(key) takes true or false" }
        } else if let one = numbers.first(where: { $0.key == key }) {
            guard value is NSNull || (value as? Double).map(one.range.contains) == true else {
                return "\(key) takes a number from \(one.range.lowerBound) to \(one.range.upperBound)"
            }
        } else {
            return "No setting \(key) can be changed from here (savannah config list)"
        }
        if value is NSNull { store.removeObject(forKey: key) } else { store.set(value, forKey: key) }
        prefs.reread()
        return nil
    }
}
