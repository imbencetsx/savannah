import SwiftUI

// [savannah] A page that didn't load gets a full page of its own, in place of
// Search's one line and Try again (Trouble, in Stage.swift): what went wrong,
// the site, Reload and Go back, and for a certificate or a site with no HTTPS
// a way on under Advanced (Tab.connection, ConnectionWarnings.swift).
// Shown by Page (Stage.swift) and by a small window (Little.swift).

/// A browser-owned interstitial, shared by regular tabs, split panes and
/// little windows.
struct ConnectionErrorPage: View {
    let tab: Tab
    let message: String
    @State private var advanced = false

    var body: some View {
        let lines = message.split(separator: "\n", maxSplits: 1).map(String.init)
        let url = tab.failedAt
        let warning = tab.connectionWarning
        let secure = warning != nil || message == "The connection isn't secure."
        GeometryReader { available in
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Image(systemName: secure ? "exclamationmark.shield" : "exclamationmark.circle")
                        .font(.system(size: 32, weight: .light))
                        .foregroundStyle(secure ? Color.orange : Palette.muted)
                        .accessibilityHidden(true)
                    Text(secure ? "Connection warning" : lines.first ?? message)
                        .font(.system(size: 27, weight: .semibold))
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let host = url?.host() {
                        Text(host)
                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                            .textSelection(.enabled)
                    }
                    if secure || lines.count > 1 {
                        Text(secure ? explanation(for: warning, message: message) : lines[1])
                            .font(.system(size: 13))
                            .foregroundStyle(Palette.muted)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if tab.canGoBack {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 10) { actions(secure: secure) }
                            VStack(alignment: .leading, spacing: 10) { actions(secure: secure) }
                        }
                    } else {
                        Button("Try again") { tab.reload() }
                            .buttonStyle(.borderedProminent)
                    }
                    if let warning {
                        DisclosureGroup("Advanced", isExpanded: $advanced) {
                            Button(continueTitle(for: warning)) {
                                tab.proceedPastConnectionFailure(warning, at: url)
                            }
                            .buttonStyle(.bordered)
                            .padding(.top, 8)
                        }
                        .font(.system(size: 13))
                    }
                }
                .frame(maxWidth: 470, alignment: .leading)
                .padding(28)
                .frame(maxWidth: .infinity, minHeight: available.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .background(Palette.ground)
        .onChange(of: warning) { advanced = false }
    }

    @ViewBuilder private func actions(secure: Bool) -> some View {
        if secure {
            Button("Go back") { tab.back() }.buttonStyle(.borderedProminent)
            Button("Try again") { tab.reload() }.buttonStyle(.bordered)
        } else {
            Button("Reload") { tab.reload() }.buttonStyle(.borderedProminent)
            Button("Go back") { tab.back() }.buttonStyle(.bordered)
        }
    }

    private func explanation(for warning: Tab.ConnectionWarning?, message: String) -> String {
        switch warning {
        case .certificate: "This site's certificate isn't trusted. Someone could see or change what you send to the site."
        case .http: "\(message) You can open the site over HTTP, where information you send won't be encrypted."
        case nil: message
        }
    }

    private func continueTitle(for warning: Tab.ConnectionWarning) -> String {
        switch warning {
        case .certificate: "Continue anyway"
        case .http: "Open over HTTP"
        }
    }
}
