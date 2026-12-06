import AppKit
import Network // [savannah]

// What you type has to be a place. There is no search here, so this either
// hands back a URL or hands back nothing — and nothing is worth saying out
// loud, because the alternative is a browser that silently does something else
// with your keystrokes.
enum Address {
    /// Schemes the window can show itself. Anything else typed with a scheme —
    /// mailto:, a custom app link — is somebody else's job and gets refused
    /// here rather than opening a blank tab.
    private static let ours: Set<String> = ["http", "https", "file", "about", "data", InternalPage.scheme]

    /// An address typed for another app, as Safari takes vnc://, ssh:// or
    /// slack:// from its field: written with a scheme the window can't show,
    /// that some app on this Mac other than Search opens. Typed by hand, so
    /// it goes to that app without a question; nothing a page asks for
    /// comes this way (see Browser.handOff). Nil for anything else, which
    /// then goes on as before: a search for what was typed.
    static func otherApp(from typed: String, opener: (URL) -> URL? = { NSWorkspace.shared.urlForApplication(toOpen: $0) }) -> URL? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" "), let split = text.range(of: "://") else { return nil }
        let scheme = text[..<split.lowerBound].lowercased()
        guard !ours.contains(scheme), !["javascript", "blob", "search"].contains(scheme),
              scheme.first?.isLetter == true,
              scheme.allSatisfy({ $0.isLetter || $0.isNumber || "+-.".contains($0) }),
              let url = URL(string: text), url.scheme?.lowercased() == scheme,
              let app = opener(url),
              Bundle(url: app)?.bundleIdentifier != Bundle.main.bundleIdentifier
        else { return nil }
        return url
    }

    /// Only committed navigation checks the disk; suggestions and dropped text never do.
    static func file(from typed: String) -> URL? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (text.hasPrefix("/") && !text.hasPrefix("//")) || text.hasPrefix("~/") else { return nil }
        let path = (text as NSString).expandingTildeInPath
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: path),
              attributes[.type] as? FileAttributeType == .typeRegular else { return nil }
        return URL(fileURLWithPath: path)
    }

    static func url(from typed: String) -> URL? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }

        // Written with a scheme, it is taken at its word.
        if let split = text.range(of: "://") {
            let scheme = text[..<split.lowerBound].lowercased()
            guard ours.contains(scheme) else { return nil }
            return URL(string: text)
        }
        if text.lowercased().hasPrefix("about:") || text.lowercased().hasPrefix("data:") {
            return URL(string: text)
        }

        // Everything else has to look like a host before it gets a scheme put
        // in front of it. "hello world" is not a website, and neither is "todo".
        let head = text.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        guard !head.contains("@") else { return nil }   // an email address
        // An unbracketed IPv6 literal is the whole host. A port needs brackets. [savannah]
        // [savannah] begin
        if head.contains(":"), IPv6Address(String(head)) != nil {
            return URL(string: "http://[\(head)]" + text.dropFirst(head.count))
        }
        // [savannah] end

        // [savannah] begin
        let hostEnd = head.firstIndex(of: "]").map { head.index(after: $0) }
            ?? head.firstIndex(of: ":") ?? head.endIndex
        let host = head[..<hostEnd].lowercased()
        let port = head[hostEnd...]
        let goodPort = port.isEmpty || (port.first == ":" && port.dropFirst().allSatisfy { $0.isASCII && $0.isNumber }
                                         && UInt16(port.dropFirst()) != nil)
        // [savannah] end

        // [savannah] begin
        let octets = host.split(separator: ".", omittingEmptySubsequences: false)
        let ipv4 = octets.count == 4 && octets.allSatisfy {
            $0.allSatisfy { $0.isASCII && $0.isNumber } && UInt8($0) != nil
        }
        let ipv6 = host.hasPrefix("[") && host.hasSuffix("]")
            && IPv6Address(String(host.dropFirst().dropLast())) != nil
        // A port makes a short hostname unambiguous. Require a letter so
        // inputs such as "12:30" still go to search.
        let shortHostWithPort = !port.isEmpty && goodPort && host.contains(where: \.isLetter) && hostLabel(host[...])
        let directHTTP = ipv4 || ipv6 || shortHostWithPort || host == "localhost"
        guard directHTTP || looksLikeDomain(host) else { return nil }
        // A domain with an odd port is still the domain, as it was before
        // ports were checked here: Foundation says whether it is an address,
        // so example.com:… isn't handed to search on our word alone.
        guard goodPort else { return directHTTP ? nil : URL(string: "https://" + text) }
        // [savannah] end

        // Local servers and IP literals commonly serve HTTP. A supplied [savannah]
        // [savannah] begin
        // scheme is handled above, so HTTPS can always be requested explicitly.
        let local = host.hasSuffix(".localhost") || lanName(host)
        return URL(string: (directHTTP || local ? "http://" : "https://") + text)
        // [savannah] end
    }

    /// A name that only means something on a home or office network: Bonjour
    /// (.local) and what routers hand out (.lan, .home, .home.arpa,
    /// .localdomain, .internal). No certificate authority names these, so
    /// https there is a failure, not a page.
    static func lanName(_ host: String) -> Bool {
        ["local", "lan", "home", "home.arpa", "localdomain", "internal"].contains { host == $0 || host.hasSuffix("." + $0) }
    }

    // [savannah] Search's line taken out here
    /// Dev servers say they are listening on 0.0.0.0 — every address this
    /// Mac has — and print that as the address to open. WebKit refuses to go
    /// there and shows nothing at all, where Chrome opens this Mac, so it is
    /// opened as localhost, the same server.
    static func reachable(_ url: URL) -> URL? {
        guard url.host() == "0.0.0.0", ["http", "https"].contains(url.scheme?.lowercased() ?? ""),
              var parts = URLComponents(url: url, resolvingAgainstBaseURL: false)
        else { return nil }
        parts.host = "localhost"
        return parts.url
    }

    private static func hostLabel(_ label: Substring) -> Bool { // [savannah]
        // [savannah] begin
        !label.isEmpty && !label.hasPrefix("-") && !label.hasSuffix("-")
            && label.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
    }
        // [savannah] end

    private static func looksLikeDomain(_ host: String) -> Bool { // [savannah]
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2, labels.allSatisfy(hostLabel) else { return false } // [savannah]

        // The last label carries the weight: a dotted thing ending in letters is
        // a domain, a dotted thing ending in digits is a version number.
        let tld = labels[labels.count - 1]
        return tld.count >= 2 && tld.allSatisfy { $0.isLetter }
    }

    /// A page's address as the field shows it for editing: something that,
    /// sent as it is, goes back to the same page. The scheme is left off only
    /// when the field would put that very scheme back, and a bare "/" only
    /// when nothing follows it — a port, a query, a fragment, plain http to
    /// somewhere that isn't this Mac or the local network, all stay.
    static func editable(_ page: URL) -> String {
        let full = page.absoluteString
        guard let scheme = page.scheme, full.lowercased().hasPrefix(scheme.lowercased() + "://") else { return full }
        let short = String(full.dropFirst(scheme.count + 3))
        var candidates = [short]
        if page.path() == "/", page.query() == nil, page.fragment() == nil, short.hasSuffix("/") {
            candidates.insert(String(short.dropLast()), at: 0)
        }
        for candidate in candidates {
            guard let back = url(from: candidate) else { continue }
            if back.absoluteString == full || back.absoluteString + "/" == full { return candidate }
        }
        return full
    }

    /// The full address when the whole field shows its shortened form. A
    /// partial selection, or text the person has changed, keeps native copy.
    static func copied(_ text: String, selection: NSRange, from page: URL?) -> String? {
        guard let page, text == editable(page), selection.location == 0,
              selection.length == (text as NSString).length else { return nil }
        return page.absoluteString
    }

    /// An address as a row shows it: without a leading www.
    static func withoutWWW(_ address: String) -> String {
        address.lowercased().hasPrefix("www.") ? String(address.dropFirst(4)) : address
    }

    /// What the tab says before the page has told us its title: the address,
    /// with the parts nobody reads taken off.
    static func pretty(_ url: URL) -> String {
        guard let host = url.host() else { return url.absoluteString }
        let bare = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        let path = url.path()
        return path.isEmpty || path == "/" ? bare : bare + path
    }
}
