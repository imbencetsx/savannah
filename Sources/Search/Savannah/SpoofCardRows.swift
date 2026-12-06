import SwiftUI

// [savannah] Spoof Mode for this website in the site card (SiteCard.swift),
// a switch like the blocker's: the page reloads in the new mode. Its
// settings a row below. Only for the tab in front, on a page it can be on for.
struct SpoofCardRows: View {
    let browser: Browser
    @ObservedObject var tab: Tab
    let close: () -> Void

    var body: some View {
        if browser.canSpoof, browser.active === tab {
            SpoofLine(browser: browser, tab: tab, close: close)
            SiteCard.Row("Spoof Mode Settings…") {
                // The card goes first, then the settings: a page coming up
                // under a popover still on its way out lands behind it.
                close()
                DispatchQueue.main.async { browser.showSpoofSettings() }
            }
        }
    }

    private struct SpoofLine: View {
        let browser: Browser
        @ObservedObject var tab: Tab
        let close: () -> Void
        @ObservedObject private var store = SpoofStore.shared

        var body: some View {
            HStack(spacing: 0) {
                Text("Spoof Mode")
                    .font(MenuMetrics.font)
                    .foregroundStyle(Color(nsColor: .labelColor))
                    .fixedSize()
                Spacer(minLength: 24)
                if let keys = ShortcutStore.shared.key(for: "view.spoof")?.display {
                    Text(keys)
                        .font(MenuMetrics.font)
                        .foregroundStyle(Color(nsColor: .secondaryLabelColor))
                        .fixedSize()
                        .padding(.trailing, 8)
                }
                Switch(on: switched)
                    .accessibilityRepresentation { Toggle("Spoof Mode", isOn: switched) }
            }
            .padding(.leading, MenuMetrics.text)
            .padding(.trailing, MenuMetrics.trailing)
            .frame(height: MenuMetrics.row)
            .help(store.coveringRule(for: tab.pageAddress).map {
                "On for \($0.host) and its subdomains; change it in Spoof Mode Settings"
            } ?? "Spoof Mode for this website; the page reloads")
        }

        /// On or off for this website. Covered by a parent domain's rule,
        /// turning it off opens Settings, where that rule is, rather than
        /// taking Spoof Mode off every one of its subdomains.
        private var switched: Binding<Bool> {
            Binding(get: { store.applies(to: tab.pageAddress) },
                    set: { on in
                        if !store.set(on, for: tab.pageAddress) {
                            close() // the card, not left over Settings
                            DispatchQueue.main.async { browser.showSpoofSettings() }
                        }
                    })
        }
    }
}
