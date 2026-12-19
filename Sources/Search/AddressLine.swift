import AppKit
import SwiftUI

// The address of the page in front, always in sight, for whoever wants it
// (Settings › Appearance › Window › Always show the address bar, #1227,
// #1240), with the site card's button at its end. Off unless asked for:
// Search shows the address when you go to change it, with ⌘L. On, it sits
// at the top of the column, as tall as a tab and in line with them, or
// before the tabs across the top, Small or Medium. With the tabs down a
// side it can go above the page instead, in a row of its own with back,
// forward and reload before it and the extensions after (Toolbar.swift).
//
// A click there is ⌘L's editing, in place: the same field, the address in
// it to type over, and the same suggestions hanging under the line rather
// than in the middle of the page (Browser.inlineEdit). ⌘L can use this line
// or the floating field (#2200). A click anywhere else puts editing away,
// as Escape does. Search's own pages show their own address, and a tab with
// nothing in it what to type.

enum AddressWidth: String, CaseIterable, Identifiable {
    case small, medium

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        }
    }

    var width: CGFloat {
        switch self {
        case .small: return 220
        case .medium: return 340
        }
    }
}

/// Where the address sits with the tabs down a side (Preferences.addressPlace).
enum AddressPlace: String, CaseIterable, Identifiable {
    case side, page

    var id: String { rawValue }

    var title: String {
        switch self {
        case .side: return "Sidebar"
        case .page: return "Above the page"
        }
    }
}

struct AddressLine: View {
    @ObservedObject var browser: Browser
    /// A tab's height in the column; the row's across the top.
    var height: CGFloat = 28
    var inSidebar = false // [savannah] Sidebar sizing's address sizes
    /// With Show only the site, the site leans towards the window's middle,
    /// as Arc's does above the page. Not in the column, where the window's
    /// middle is off past the line's end: there it sits in the line's
    /// middle and stays there (#2339, #2394).
    var towardsWindow = true
    var trailing: AnyView? = nil
    /// The site card under the button's end of the line rather than its
    /// start: across the top, where the line is a row's width (#1967).
    var cardAtEnd = false
    /// One page of a split's own line (PaneToolbar); nil, the page in front.
    var tab: Tab? = nil
    /// Another space's bar on its way in (SpaceAddressSlide): not the bar Zen's field opens at. [savannah]
    var travelling = false // [savannah]

    /// The room after it, before the tabs across the top.
    static let after: CGFloat = 8

    /// The words as last drawn and the width they ask for, and the line
    /// round them, in the window. Test runs only.
    @MainActor static var drawn: (label: CGRect, wants: CGFloat)?
    @MainActor static var drawnLine: CGRect?

    var body: some View {
        // The tab says when its address changes; the browser only which tab.
        // [savannah] begin: where Zen's field opens, this bar's place, kept
        // across tabs and let go of when the bar goes (a split page's own
        // line isn't one of the bars)
        Group {
            if let tab = tab ?? browser.active {
                Shown(browser: browser, prefs: browser.prefs, tab: tab, pane: self.tab != nil,
                      height: height, inSidebar: inSidebar, trailing: trailing, cardAtEnd: cardAtEnd, towardsWindow: towardsWindow).id(tab.id)
            }
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if !travelling { FloatingAddress.place(browser, $0, at: bar) } }
        .onDisappear { if !travelling { FloatingAddress.forget(browser, at: bar) } }
        // [savannah] end
    }

    /// Which of Search's three bars this is. [savannah]
    private var bar: FloatingAddress.Bar { inSidebar ? .side : cardAtEnd ? .top : .toolbar } // [savannah]

    private struct Shown: View {
        @AppStorage(AddressGlow.key, store: Store.settings) private var addressGlow = false // [savannah] optional loading glow
        @ObservedObject var browser: Browser
        @ObservedObject var prefs: Preferences
        @ObservedObject var tab: Tab
        /// A split page's own line: only the line of the page in front edits.
        let pane: Bool
        let height: CGFloat
        let inSidebar: Bool // [savannah]
        let trailing: AnyView?
        let cardAtEnd: Bool
        let towardsWindow: Bool
        @Environment(\.greys) private var greys
        @Environment(\.sideGlass) private var sideGlass // [savannah]
        @Environment(\.cleanLook) private var cleanLook // [savannah]
        @State private var hovering = false // [savannah] Clean look's buttons
        @State private var frame: CGRect = .zero
        @State private var hovered = false
        /// Where the site's room is, for centring it on the window.
        @State private var middle: CGRect = .zero
        /// How wide the site and its link are, in that room.
        @State private var site: CGFloat = 0
        @State private var clicks: Any?
        /// The line and its site button, for the site card to hang under.
        @State private var line = ViewAnchor.Box()
        @State private var options = ViewAnchor.Box()

        private var address: String { tab.page?.url.absoluteString ?? tab.address?.absoluteString ?? "" }
        // [savannah] begin: the site alone at rest (oasis)
        /// At rest, a web page reads as its site alone, as the address bar's
        /// panel is about the site (oasis): twitch.tv, not the whole address.
        private var siteName: String {
            guard tab.isWeb, let url = tab.page?.url ?? tab.address, let host = url.host(), !host.isEmpty else { return address }
            return Address.withoutWWW(host)
        }
        // [savannah] end

        /// With Show only the site: the host without www., for a web page;
        /// anything else as it is.
        private var shown: String {
            guard prefs.siteOnlyAddress, tab.isWeb, let host = URL(string: address)?.host(), !host.isEmpty else { return address }
            return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        }

        /// Arc's line: only the site, with no field around it at rest.
        private var bare: Bool { prefs.siteOnlyAddress && tab.isWeb && !address.isEmpty }

        private var label: some View {
            Text(address.isEmpty ? "Search or enter address" : shown)
                .font(.system(size: bare ? 13 : 12, weight: bare ? .medium : .regular))
                .foregroundStyle(address.isEmpty ? Palette.faint : bare ? Palette.ink : Palette.muted)
                .lineLimit(1)
                .truncationMode(.middle)
                // Where it is drawn, for the bench (`columnscroll`). Test runs only.
                .background {
                    if Store.testing {
                        Color.clear
                            .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { label in
                                let wants = NSAttributedString(string: address.isEmpty ? "Search or enter address" : shown,
                                                               attributes: [.font: NSFont.systemFont(ofSize: bare ? 13 : 12, weight: bare ? .medium : .regular)]).size().width
                                AddressLine.drawn = (label, wants)
                            }
                    }
                }
        }

        /// How far the site moves to sit at the window's middle, no further
        /// than a quarter of its room either way, nor past the room's edge:
        /// in the column, the window's middle is off past the line's end
        /// (#2339).
        private var toCentre: CGFloat {
            // Read when the body is, so a stale answer stood until the
            // pointer came over the line and moved the site then (#2394):
            // in the column, no lean at all.
            guard towardsWindow, let width = line.view?.window?.contentView?.bounds.width, middle.width > 0 else { return 0 }
            let shift = width / 2 - middle.midX
            let most = min(middle.width / 4, max(0, (middle.width - site) / 2))
            return min(max(shift, -most), most)
        }

        private var editing: Bool { browser.editingInline && (!pane || browser.activeID == tab.id) }

        var body: some View {
            HStack(spacing: 6) {
                if editing {
                    if let site = browser.siteChip { SiteChipInline(site: site) } // [savannah] the site searched, in sight
                    AddressField(browser: browser, size: inSidebar ? browser.prefs.sidebarSize(.addressText) - 1 : 12) // [savannah]
                } else {
                    // Show only the site, as Arc with Show Full URLs off: the
                    // site centred, a link before it that copies the whole
                    // address. A click on the line still edits the full one.
                    if prefs.siteOnlyAddress {
                        // Centred on the window, not between the buttons, as
                        // Arc's: in full screen, right under the notch. A
                        // split page's own line, on its page.
                        HStack(spacing: 2) {
                            if tab.isWeb {
                                button("link", help: "Copy Address") { browser.copyAddress(of: tab) }
                            }
                            label
                        }
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { site = $0 }
                        .frame(maxWidth: .infinity)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { middle = $0 }
                        .offset(x: pane ? 0 : toCentre)
                    } else { // [savannah] begin: the site, in ink, sized, with the address as help
                    Text(siteName.isEmpty ? "Search or enter address" : siteName)
                        .font(.system(size: inSidebar ? browser.prefs.sidebarSize(.addressText) : 13, weight: cleanLook && inSidebar ? .semibold : .medium))
                        // The column's own faint ink, as New tab's: see-through,
                        // so it keeps its contrast on glass, where the opaque
                        // grey all but vanished into what is behind.
                        .foregroundStyle(siteName.isEmpty ? greys.faint : Palette.ink)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .layoutPriority(1) // the host before the buttons, in a narrow column
                        .help(address)
                    Spacer(minLength: 0)
                    } // [savannah] end
                    // [savannah] Clean look: the buttons only under the pointer
                    Group { // [savannah]
                    if let trailing { trailing }
                    // [savannah] begin: copy the page's address; in a narrow
                    // column the host keeps the room, and ⇧⌘C still copies
                    if tab.isWeb, !prefs.siteOnlyAddress, !inSidebar || frame.width >= Self.roomForCopy { // [savannah] (with Show only the site, Search's link)
                        button("link", help: "Copy Address") { browser.copyAddress() }
                    }
                    // [savannah] end
                    // The site card (#1240), for a page on the web.
                    if tab.isWeb {
                        // [savannah] begin: SiteHub's popover in place of the site card
                        button("switch.2", help: "Site Settings, Extensions and More") {
                            guard let button = options.view else { return }
                            SiteHubPanel.toggle(for: tab, in: browser, from: button)
                        }
                        .background(ViewAnchor(box: options))
                        .accessibilityLabel("Site Settings, Extensions and More")
                        .onDisappear {
                            if let button = options.view, SiteHubPanel.button === button {
                                SiteCardPanel.hide()
                            }
                        }
                        // [savannah] end
                    }
                    } // [savannah]
                    .modifier(CleanLook.Reveal(hidden: cleanLook && inSidebar && !hovering)) // [savannah]
                }
            }
            .opacity(FloatingAddress.covers(browser) ? 0 : 1) // [savannah] under Zen's field, the field's words alone
            .font(.system(size: 12))
            .padding(.leading, 10)
            .padding(.trailing, editing || !tab.isWeb ? 10 : 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height)
            .sideGlassGround(sideGlass && inSidebar, role: .address, corner: 9) { // [savannah] SideGlass
                // [savannah] begin: Search's bare line, with Show only the site:
                // the site on the row's own ground, the field's grey only under
                // the pointer and while it's typed in.
                // [savannah] end
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(bare && !editing && !hovering ? .clear : greys.hover) // [savannah] Search: .background(…, in: …)
            } // [savannah]
            .overlay { // [savannah] begin: optional loading glow
                if addressGlow {
                    AddressGlow(nav: tab.nav, tab: tab, colours: AddressGlow.colours(for: browser), corner: 9)
                }
            } // [savannah] end
            .background(ViewAnchor(box: line))
            .contentShape(Rectangle())
            .onHover { hovering = $0 } // [savannah] Clean look, and Search's bare line (Search: hovered)
            .onTapGesture {
                // A split page's line edits that page's address.
                if pane, browser.activeID != tab.id { browser.focusPane(tab) }
                FloatingAddress.click(browser, blank: tab.isBlank) // [savannah] Zen's floating address
            }
            .shortcutHelp("Type an address or a search", "file.openAddress")
            // ⌘L's suggestions, hanging under the line at its width.
            .overlay(alignment: .topLeading) {
                if editing {
                    OasisOmnibox(browser: browser, over: false, listOnly: frame.width) // [savannah]
                        .offset(y: height + 4)
                }
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                frame = $0
                if Store.testing { AddressLine.drawnLine = $0 }
            }
            .onChange(of: editing, initial: true) { _, on in watch(on); if on { FloatingAddress.settleKeys(browser) } } // [savannah]
            .onDisappear { watch(false) }
        }

        /// While it is being typed in, a click anywhere but the line and its
        /// suggestions puts it away, as Escape does; the click goes on to
        /// whatever it was for.
        private func watch(_ on: Bool) {
            if let clicks { NSEvent.removeMonitor(clicks) }
            clicks = nil
            guard on else { return }
            clicks = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { event in
                MainActor.assumeIsolated {
                    guard browser.editingInline, let view = event.window?.contentView else { return }
                    let at = event.locationInWindow
                    let point = CGPoint(x: at.x, y: view.bounds.height - at.y)
                    // The line, and the room under it its suggestions take:
                    // a row is about 44 points, the list's edge 12 more.
                    let below = browser.offers.isEmpty ? 0 : CGFloat(browser.offers.count) * 44 + 16
                    let room = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height + below)
                    guard !room.contains(point) else { return }
                    browser.dismiss()
                }
                return event
            }
        }

        /// The line's width under which Copy Address steps aside. [savannah]
        static let roomForCopy: CGFloat = 170 // [savannah]

        private func button(_ symbol: String, help: String, action: @escaping () -> Void) -> some View {
            Button(action: action) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium)) // [savannah] begin
                    .foregroundStyle(greys.controlInk)
                    .frame(width: inSidebar ? browser.prefs.sidebarSize(.addressButton) : 22, height: 22) // [savannah] end
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(help)
        }
    }
}

/// The AppKit view under a SwiftUI one, for a window to hang beside it.
private struct ViewAnchor: NSViewRepresentable {
    final class Box { weak var view: NSView? }
    let box: Box

    func makeNSView(context: Context) -> NSView {
        let view = NSView()
        box.view = view
        return view
    }

    func updateNSView(_ view: NSView, context: Context) { box.view = view }
}
