import Foundation

// [savannah] What a failed load can go on from: a certificate macOS doesn't
// trust, or a site that has no HTTPS. The tab keeps the load it was making
// (Browser's decidePolicyFor), and when it fails with one of these the
// error page (ConnectionErrorPage.swift) offers to go on, under Advanced:
// past the certificate (Dialogs.excused), or once over plain HTTP, for that
// address only and a GET only. Anything else the tab does forgets it.
// Search's Tab holds one of these (`connection`) and says when it goes
// somewhere, stops, or commits; everything else is here.
@MainActor
final class TabConnection {
    enum Warning: Equatable {
        case certificate(String)
        case http(URL)
    }

    struct Attempt: Equatable {
        let id = UUID()
        let url: URL
        let isGET: Bool
    }

    /// What the failure shown can go on past, if anything.
    var warning: Warning?
    /// The load under way: what a certificate or a fallback is checked against.
    var attempt: Attempt?
    /// The one address plain HTTP is let through for, once.
    private var allowHTTPOnce: URL?

    /// The tab going back or forward, reloading, stopping, closing, or
    /// shown a page of its own.
    func reset() {
        attempt = nil
        allowHTTPOnce = nil
        // A warning's Continue belongs to the load it stopped: none of
        // these goes on with it. (Tab's failedAt, which reload reads, is
        // the tab's own and stays.)
        warning = nil
    }

    /// The tab going to `url`, and over HTTP if `allowInsecure`.
    func going(to url: URL, allowInsecure: Bool) {
        attempt = nil
        allowHTTPOnce = allowInsecure && url.scheme == "http" ? url : nil
    }

    /// A load starting: whether it is the one HTTP was let through for.
    func begin(_ url: URL, method: String?, form: Bool) -> Bool {
        let isGET = (method ?? "GET").uppercased() == "GET" && !form
        attempt = Attempt(url: url, isGET: isGET)
        warning = nil
        let allowed = allowHTTPOnce
        allowHTTPOnce = nil
        return isGET && allowed == url
    }
}

extension Tab {
    typealias ConnectionWarning = TabConnection.Warning
    typealias NavigationAttempt = TabConnection.Attempt

    var connectionWarning: ConnectionWarning? { connection.warning }
    var navigationAttempt: NavigationAttempt? { connection.attempt }

    func beginNavigation(to url: URL, method: String?, form: Bool) -> Bool {
        connection.begin(url, method: method, form: form)
    }

    func showConnectionFailure(_ message: String, warning: ConnectionWarning? = nil) {
        connection.warning = warning
        failure = message
    }

    func proceedPastConnectionFailure(_ warning: ConnectionWarning?, at url: URL?) {
        guard let warning, warning == connection.warning, let url, url == failedAt else { return }
        connection.warning = nil
        switch warning {
        case .certificate(let exception):
            Dialogs.excused.insert(exception)
            reload()
        case .http(let fallback):
            go(to: fallback, allowInsecure: true)
        }
    }
}
