import AppKit
import SwiftUI

// [savannah] oasis's ⌘T field, in place of Search's (Omnibox, in
// Omnibox.swift, which is kept as Search has it): a capsule of the Mac's
// Liquid Glass over the page from macOS 26 (dark glass before it), larger
// type centred in it, a send button at its end, the suggestions on the same
// glass under it, and a coloured glow while typing.
// Laid out a little above the middle, the same height for a blank tab and
// a page, so HomeGrid, HomeTiles, OpenTabs (Welcome.swift) and the iPhone
// line hang under it by `fieldBottom`. Made wherever Search made its
// Omnibox: ContentView (App.swift), SplitStage (SplitView.swift) and the
// address line's list (AddressLine.swift).
//
// It shares with Search's field the AddressField under the text (centred,
// in the colour asked for), the list's rows (Omnibox.Row, on glass) and the
// shake when an address is refused. A fix Search makes to its own Omnibox
// doesn't reach this one by itself: see PATCHES.md.

struct OasisOmnibox: View {
    @ObservedObject var browser: Browser
    @ObservedObject private var typing: FieldState
    /// Raised over a page by a shortcut, or standing on an empty tab.
    let over: Bool

    nonisolated private static let fieldHeight: CGFloat = 76
    /// The field's corners: a squircle's, not a pill's.
    nonisolated static let fieldCorner: CGFloat = 24
    nonisolated static let maximumWidth: CGFloat = 640

    /// Over a peek, room kept either side for its buttons beside the panel
    /// (close, open as a tab, keep beside), which the field would cover.
    nonisolated static let peekRoom: CGFloat = 120

    nonisolated static func fieldWidth(in width: CGFloat) -> CGFloat {
        min(maximumWidth, max(0, width - 64))
    }

    /// Centred on a window that wide, this field and its list stand clear
    /// of a column that wide at the window's side, with a margin: Search's
    /// `Omnibox.clearsColumn`, for this field's own width (#2254).
    nonisolated static func clearsColumn(window: CGFloat, column: CGFloat) -> Bool {
        guard column > 0 else { return true }
        return (window - fieldWidth(in: window)) / 2 >= column + 14
    }

    nonisolated static func fieldBottom(in height: CGFloat) -> CGFloat {
        height / 2 - fieldLift(in: height) + fieldHeight / 2
    }

    nonisolated private static func fieldLift(in height: CGFloat) -> CGFloat {
        min(120, height * 0.16)
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var shake: CGFloat = 0
    @State private var refused = false
    @State private var typingGlow = 0.0

    private var glass: Bool { !reduceTransparency }
    /// The Mac's own Liquid Glass, from macOS 26: the field and its list
    /// are panes of it, in the window's light or dark, as Zen's and the
    /// Mac's own fields are.
    private var liquid: Bool {
        guard glass else { return false }
        if #available(macOS 26, *) { return true }
        return false
    }
    /// White type on dark glass in dark mode, whatever the page behind: a
    /// white page must not wash the field out. Liquid Glass from macOS 26,
    /// in its dark variant and tinted (FieldGlass); the dark backdrop
    /// before it. In light mode, ink on white frost (DarkGlass.frost).
    private var dark: Bool { glass && colorScheme == .dark }
    private var moves: Bool { !reduceMotion && !Motion.reduced }
    private var hasSuggestions: Bool { !browser.offers.isEmpty || browser.siteOffer != nil || browser.switcherNote != nil }

    /// Sized to a pane of a split rather than to the window.
    var fitted = false
    /// The page whose pane this field stands on, with Split View on.
    var tab: Tab.ID?
    /// Only the list, as wide as this, for the address line's field
    /// (AddressLine.swift), which stands where the line is.
    var listOnly: CGFloat?

    /// Centred on the window and nearer its top, as Spotlight's, for
    /// Settings › The field in the middle of the window (idea 753).
    var high = false

    /// Where the address bar is in the window, for its field opened where
    /// it stands, as Zen's does (FloatingAddress): the field over the bar,
    /// wider than it, the suggestions under it. Nil: centred, as ever.
    var anchor: CGRect?

    /// The page's card corners, for the cover over a pane (see CardClip):
    /// cut to them, as the page under it is, not square over them. Nought
    /// for a cover over more than a card (the whole window's field).
    var corner: CGFloat = 0
    var squareTop = false

    nonisolated static let anchoredHeight: CGFloat = 44
    /// The least the words typed get beside a site chip and the send button.
    nonisolated static let wordsRoom: CGFloat = 120
    nonisolated static let anchoredWidth: CGFloat = 600

    init(browser: Browser, over: Bool, fitted: Bool = false, tab: Tab.ID? = nil, listOnly: CGFloat? = nil, high: Bool = false,
         anchor: CGRect? = nil, corner: CGFloat = 0, squareTop: Bool = false) {
        self.anchor = anchor
        self.corner = corner
        self.squareTop = squareTop
        self.high = high
        self.browser = browser
        self.typing = browser.typing
        self.over = over
        self.fitted = fitted
        self.tab = tab
        self.listOnly = listOnly
    }

    var body: some View {
        Group {
            if let width = listOnly {
                if browser.fieldShowing, hasSuggestions {
                    suggestions(glass: false)
                        .padding(6)
                        .background(Palette.ground, in: RoundedRectangle(cornerRadius: 14))
                        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.hairline))
                        .shadow(color: .black.opacity(0.07), radius: 20, y: 6)
                        .transition(.scale(scale: 0.98, anchor: .top).combined(with: .opacity))
                        .frame(width: width)
                }
            } else {
                GeometryReader { geometry in
                    if let anchor {
                        anchored(at: anchor, in: geometry)
                    } else {
                        content(width: Self.fieldWidth(in: geometry.size.width - (browser.peekInFront || FloatingAddress.openedOverPeek(browser) ? Self.peekRoom : 0)), height: geometry.size.height)
                    }
                }
                // The address bar can sit in the title bar's band.
                .ignoresSafeArea(edges: anchor == nil ? [] : .all)
            }
        }
        .allowsHitTesting(browser.fieldShowing)
    }

    private func content(width: CGFloat, height: CGFloat) -> some View {
        let listHeight = max(0, min(330, height * 0.66 - 58))
        return ZStack(alignment: high ? .top : .center) {
            // Keep the cover independent of the field's entry animation.
            // Only the field on show takes the keys.
            if browser.fieldShowing, !browser.editingInline, high || !browser.fieldOnWindow {
                if over {
                    // Reset the cursor over the dimmed cover and floating tiles
                    // when leaving the address field (#2039).
                    CursorGround()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .ignoresSafeArea(.all, edges: fitted ? [] : .all)
                    // The page is still there, just out of the way.
                    // Or out of sight, for whoever asked (Settings › Hide
                    // the page behind the field).
                    Metrics.cardOutline(corner, squareTop: squareTop)
                        .fill(browser.prefs.fieldHidesPage ? Palette.ground : .black.opacity(0.14))
                        // The whole pane still puts the field away: the
                        // page's view, cut round only to the eye, would take
                        // a click in its corners.
                        .contentShape(Rectangle())
                        .ignoresSafeArea(.all, edges: fitted ? [] : .all)
                        .onTapGesture { browser.dismiss() }
                        .transition(.opacity)
                }

                let showsList = !browser.offers.isEmpty || browser.siteOffer != nil || browser.switcherNote != nil
                let showsTiles = over && HomeTiles.showing(browser)

                field(tight: Self.tight(width))
                    .frame(width: width)
                    // In ⌘T's floating field, site chips sit under the list
                    // (or right under the field when there is none), so
                    // typing never shifts the list up (#1951).
                    .overlay(alignment: .top) {
                        if (showsList && listHeight > 0) || showsTiles {
                            VStack(spacing: 12) {
                                if showsList, listHeight > 0 {
                                    centeredList(maxHeight: listHeight)
                                }
                                if showsTiles {
                                    HomeTiles(browser: browser, floating: true, floatingWidth: width)
                                        .transition(.opacity)
                                }
                            }
                            .offset(y: Self.fieldHeight + 12)
                        }
                    }
                    .animation(Motion.quick, value: showsList)
                    .animation(Motion.quick, value: showsTiles)
                    .animation(Motion.settle, value: refused)
                    .modifier(SearchFieldEntry(moves: moves))
                    .padding(.top, high ? height * 0.24 : 0)
                    .offset(y: high ? 0 : -Self.fieldLift(in: height))
                    .transition(.asymmetric(insertion: .identity, removal: .opacity))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - opened where the address bar is

    /// Where the field opened from the address bar goes in this view: over
    /// the bar, a little wider on either side, kept inside the window. A bar
    /// in the title bar's band (above the page, or with the tabs on top)
    /// sits beside the window's buttons, `lights` in the window, on either
    /// side of it: the field grows away from them, never over them, and
    /// where that leaves too little room it opens under the band instead.
    nonisolated static func anchoredFrame(_ anchor: CGRect, origin: CGPoint, room: CGSize, lights: CGRect? = nil) -> CGRect {
        let bar = anchor.offsetBy(dx: -origin.x, dy: -origin.y)
        var lead: CGFloat = 8
        var end = room.width - 8
        let banded = bar.midY < titleBand
        if banded {
            if let lights = lights?.offsetBy(dx: -origin.x, dy: -origin.y), !lights.isEmpty {
                if lights.maxX <= bar.midX { lead = max(lead, lights.maxX + 8) } else { end = min(end, lights.minX - 8) }
            } else {
                lead = max(lead, bar.minX - 4)
            }
        }
        let y: CGFloat
        if banded, end - lead < leastWidth {
            // Too tight beside the buttons: under them, the window's width.
            (lead, end) = (8, room.width - 8)
            y = titleBand + 4
        } else {
            y = max(4, bar.midY - anchoredHeight / 2)
        }
        let width = max(0, min(max(bar.width + 8, anchoredWidth), end - lead))
        let x = min(max(lead, bar.minX - 4), max(lead, end - width))
        return CGRect(x: x, y: y, width: width, height: anchoredHeight)
    }

    /// The narrowest the field opens beside the window's buttons: the
    /// words, a site chip and the room between.
    nonisolated static let leastWidth: CGFloat = 320

    /// The window's own buttons, in its coordinates (top left), if shown.
    @MainActor static func lights(in window: NSWindow?) -> CGRect? {
        guard let window, let close = window.standardWindowButton(.closeButton),
              let zoom = window.standardWindowButton(.zoomButton), !close.isHiddenOrHasHiddenAncestor else { return nil }
        let frame = close.convert(close.bounds, to: nil).union(zoom.convert(zoom.bounds, to: nil))
        return CGRect(x: frame.minX, y: window.frame.height - frame.maxY, width: frame.width, height: frame.height)
    }

    /// How far down the window's buttons reach: a bar centred above this
    /// is in their row.
    nonisolated static let titleBand: CGFloat = 40

    @ViewBuilder
    private func anchored(at anchor: CGRect, in geometry: GeometryProxy) -> some View {
        let room = geometry.size
        let place = Self.anchoredFrame(anchor, origin: geometry.frame(in: .global).origin, room: room, lights: Self.lights(in: browser.window))
        let listHeight = max(0, min(360, room.height - place.maxY - 24))
        let showsList = hasSuggestions && listHeight > 0
        ZStack(alignment: .topLeading) {
            if browser.fieldShowing, !browser.editingInline {
                CursorGround()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                // The page a shade back, and a click on it puts the field away.
                Rectangle()
                    .fill(browser.prefs.fieldHidesPage ? Palette.ground : .black.opacity(0.06))
                    .contentShape(Rectangle())
                    .onTapGesture { putAway() }
                    .transition(.opacity)
                VStack(alignment: .leading, spacing: 8) {
                    compactField
                        .frame(width: place.width)
                    if showsList {
                        centeredList(maxHeight: listHeight, backed: true)
                            .frame(width: place.width)
                    }
                }
                .animation(Motion.quick, value: showsList)
                .offset(x: place.minX, y: place.minY)
                .transition(.scale(scale: 0.97, anchor: .topLeading).combined(with: .opacity))
            }
        }
        .frame(width: room.width, height: room.height, alignment: .topLeading)
    }

    /// A click beside the field: all of it goes, a locked site with it,
    /// where Escape lets go of the site first.
    private func putAway() {
        browser.siteChip = nil
        browser.dismiss()
    }

    /// The field as the address bar's own, grown: its type and height,
    /// left-aligned, on the same glass as the field in the middle.
    private var compactField: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return HStack(spacing: 8) {
            if let site = browser.siteChip {
                GlassSiteChip(site: site, glass: dark)
                    .transition(.scale(scale: 0.9, anchor: .leading).combined(with: .opacity))
            }
            AddressField(browser: browser, tab: tab, size: 15, textColor: dark ? .white : Palette.NS.ink, styled: true)
                .frame(minWidth: Self.wordsRoom, maxWidth: .infinity)
                .layoutPriority(1)
                .frame(height: 24)
        }
        .foregroundStyle(dark ? Color.white : Palette.ink)
        .padding(.horizontal, 14)
        .frame(height: Self.anchoredHeight)
        .background {
            if dark && !liquid {
                ZStack {
                    SearchFieldBackdrop(cornerRadius: 12).allowsHitTesting(false).accessibilityHidden(true)
                    shape.fill(.black.opacity(0.32))
                }
                .shadow(color: .black.opacity(0.18), radius: 18, y: 6)
            } else if !liquid {
                shape.fill(Color(nsColor: .windowBackgroundColor))
                    .shadow(color: .black.opacity(0.14), radius: 18, y: 6)
            } else {
                // Over the column's own rows and the bar's address: the
                // window's ground on the glass, so nothing reads through.
                shape.fill(Palette.ground.opacity(Self.backing))
            }
        }
        .modifier(FieldGlass(on: liquid, shape: shape, interactive: true))
        .environment(\.colorScheme, dark ? .dark : colorScheme)
        .overlay {
            shape.strokeBorder(.red.opacity(refused ? 0.35 : 0)).allowsHitTesting(false)
        }
        .modifier(Shake(travel: shake))
        .onAppear {
            shake = 0
            refused = false
        }
        .onChange(of: browser.refusals) { _, _ in
            shake = 0
            refused = true
            if moves { withAnimation(.easeOut(duration: 0.5)) { shake = 1 } }
        }
        .onChange(of: browser.typed) { _, _ in
            withAnimation(Motion.quick) { refused = false }
        }
    }

    // MARK: - in the middle

    /// A field narrower than this (a blank page of 192 points) keeps its
    /// words and its send button inside it: less air, a smaller least
    /// room for the words, no word of where Return goes.
    nonisolated static let tightField: CGFloat = 300
    nonisolated static func tight(_ width: CGFloat) -> Bool { width < tightField }

    private func field(tight: Bool) -> some View {
        // A squircle, as Apple draws its fields, matching the AppKit
        // backdrop's corners beneath the fill.
        let capsule = Squircle.shape(Self.fieldCorner)
        let hasWords = !browser.typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: 8) {
            if let site = browser.siteChip {
                GlassSiteChip(site: site, glass: dark)
                    .transition(.scale(scale: 0.9, anchor: .leading).combined(with: .opacity))
            }
            AddressField(browser: browser, tab: tab, size: 23, centered: true, textColor: dark ? .white : Palette.NS.ink)
                .frame(minWidth: tight ? 48 : Self.wordsRoom, maxWidth: .infinity)
                .layoutPriority(1)
                .frame(height: 32)
            // Where Return goes, while there are words to send: ⌘T's field
            // and ⌘L's look the same, and ⌘T over ⌘L keeps the words; over
            // a peek, the peek.
            if hasWords, browser.active?.isBlank == false, !tight {
                Text(browser.launching || browser.summoning ? "New tab" : browser.editingPeek ? "Peek" : "This tab")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(dark ? Color.white.opacity(0.7) : Palette.ink.opacity(0.62))
                    .lineLimit(1)
                    .fixedSize()
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
            Button {
                browser.submit()
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 18, weight: .medium))
                    .frame(width: 38, height: 38)
                    .background((dark ? Color.white : .primary).opacity(0.08), in: Squircle.shape(12))
                    .contentShape(Squircle.shape(12))
                    .opacity(hasWords ? 1 : 0.4)
            }
            .buttonStyle(.plain)
            .disabled(!hasWords)
            .help("Open website or search")
            .accessibilityLabel("Open website or search")
        }
        .foregroundStyle(dark ? Color.white : Palette.ink)
        .animation(Motion.quick, value: browser.siteChip)
        .frame(minHeight: Self.fieldHeight)
        .padding(.leading, tight ? 14 : 28)
        .padding(.trailing, tight ? 8 : 19)
        .background {
            if dark && !liquid {
                capsule.fill(
                    LinearGradient(stops: [
                        .init(color: .black.opacity(0.96), location: 0),
                        .init(color: .black.opacity(0.75), location: 0.28),
                        .init(color: .black.opacity(0.32), location: 0.60),
                        .init(color: .clear, location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                )
                .shadow(color: .black.opacity(0.10), radius: 24, y: 8)
                .background { SearchFieldBackdrop(cornerRadius: Self.fieldCorner).allowsHitTesting(false).accessibilityHidden(true) }
            } else if !liquid {
                capsule.fill(Color(nsColor: .windowBackgroundColor))
                    .shadow(color: .black.opacity(0.10), radius: 24, y: 8)
            }
        }
        .modifier(FieldGlass(on: liquid, shape: capsule, interactive: true))
        .environment(\.colorScheme, dark ? .dark : colorScheme)
        .overlay {
            if glass {
                capsule.strokeBorder(glow, lineWidth: 2).blur(radius: 7)
                    .opacity(0.15 + (moves ? typingGlow * 0.09 : 0))
                    .allowsHitTesting(false)
                capsule.strokeBorder(glow, lineWidth: 0.8).opacity(0.18)
                    .allowsHitTesting(false)
            }
            capsule.strokeBorder(.red.opacity(refused ? 0.35 : 0))
                .allowsHitTesting(false)
        }
        .modifier(Shake(travel: shake))
        .onAppear {
            shake = 0
            refused = false
            typingGlow = 0
        }
        .onChange(of: browser.refusals) { _, _ in
            shake = 0
            refused = true
            if moves { withAnimation(.easeOut(duration: 0.5)) { shake = 1 } }
        }
        .onChange(of: browser.typed) { _, _ in
            withAnimation(Motion.quick) { refused = false }
            if moves, glass { withAnimation(.easeOut(duration: 0.12)) { typingGlow = 1 } }
        }
        .task(id: browser.typed) {
            guard moves, glass else { typingGlow = 0; return }
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            withAnimation(.easeOut(duration: 0.3)) { typingGlow = 0 }
        }
    }

    private var glow: AngularGradient {
        AngularGradient(
            colors: dark || colorScheme == .dark ? [.white, .white] : [.red, .orange, .pink, .purple, .red],
            center: .center
        )
    }

    /// How much of the window's ground lies on the glass where the field
    /// opens over the column (the bar's field and its list).
    nonisolated static let backing: Double = 0.9

    private func centeredList(maxHeight: CGFloat, backed: Bool = false) -> some View {
        let shape = Squircle.shape(18)
        let rows = suggestions(glass: dark).padding(6)
        return ViewThatFits(in: .vertical) {
            rows.fixedSize(horizontal: false, vertical: true)
            ScrollViewReader { scroller in
                ScrollView { rows }
                    .onChange(of: browser.picked, initial: true) { _, picked in
                        if let picked, browser.offers.indices.contains(picked) {
                            scroller.scrollTo(browser.offers[picked].id)
                        }
                    }
            }
        }
        .background {
            if dark && !liquid {
                SearchFieldBackdrop(cornerRadius: 18).allowsHitTesting(false).accessibilityHidden(true)
            } else if !liquid {
                shape.fill(Color(nsColor: .windowBackgroundColor))
            } else if backed {
                shape.fill(Palette.ground.opacity(Self.backing))
            }
        }
        .overlay {
            if !liquid {
                shape.strokeBorder(dark ? Color.white.opacity(0.12) : Palette.hairline).allowsHitTesting(false)
            }
        }
        .shadow(color: .black.opacity(liquid ? 0 : 0.10), radius: 24, y: 8)
        .modifier(FieldGlass(on: liquid, shape: shape))
        .environment(\.colorScheme, dark ? .dark : colorScheme)
        // The overlay proposes the height of the capsule. Give the list
        // the room under it, while drawing the backing only around its rows.
        .frame(height: maxHeight, alignment: .top)
        .transition(.opacity)
    }

    private func suggestions(glass: Bool) -> some View {
        VStack(spacing: 0) {
            if let site = browser.siteOffer {
                GlassSiteOfferRow(site: site, glass: glass)
                    .contentShape(Rectangle())
                    .onTapGesture { _ = browser.lockSiteOffer() }
            }
            ForEach(Array(browser.offers.enumerated()), id: \.element.id) { index, offer in
                Omnibox.Row(offer: offer, picked: browser.picked == index, glass: glass)
                    .contentShape(Rectangle())
                    .onTapGesture { browser.take(offer) }
            }
            if let note = browser.switcherNote {
                Text(note)
                    .font(.system(size: 13))
                    .foregroundStyle(glass ? Color.white.opacity(0.6) : Palette.muted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
            }
        }
        .environment(\.colorScheme, glass ? .dark : colorScheme)
    }
}

/// A site's icon when this Mac has it, or a glass.
private struct GlassSiteIcon: View {
    let site: SearchSite
    let glass: Bool
    var body: some View {
        let host = site.host.split(separator: "/").first.map(String.init) ?? site.host
        // By where its search goes first, as the rows below it are, so the
        // chip and its rows wear one mark: Wikipedia's icon is kept under
        // en.wikipedia.org, not the wikipedia.org the site is named by.
        if let icon = Favicons.shared.cached(for: site.url(for: "x"))
            ?? Favicons.shared.cached(host) ?? Favicons.shared.cached("www." + host) {
            Image(nsImage: icon)
                .resizable()
                .interpolation(.high)
                .frame(width: 14, height: 14)
                .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        } else {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(glass ? Color.white.opacity(0.6) : Palette.muted)
                .frame(width: 14, height: 14)
        }
    }
}

/// The site Tab put in the field: its icon and name, in the field's grey,
/// before what is typed.
private struct GlassSiteChip: View {
    let site: SearchSite
    let glass: Bool
    var body: some View {
        HStack(spacing: 6) {
            GlassSiteIcon(site: site, glass: glass)
            // The name gives way before the words typed beside it do, and
            // goes altogether where there is no room for it: the icon stays.
            ViewThatFits(in: .horizontal) {
                Text(site.name)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(glass ? Color.white : Palette.ink)
                    .lineLimit(1)
                    .fixedSize()
                Color.clear.frame(width: 0, height: 0)
            }
        }
        .help("Searching \(site.name)")
        .padding(.horizontal, 8)
        .frame(height: 22)
        .background(glass ? Color.white.opacity(0.12) : Palette.wash, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Searching \(site.name)")
    }
}

/// The site searched, in the address bar's own field (AddressLine), as the
/// floating field shows it: a locked site in sight wherever it is typed.
struct SiteChipInline: View {
    let site: SearchSite
    var body: some View { GlassSiteChip(site: site, glass: false) }
}

/// "Search Reddit", first in the list, with the key that takes it.
private struct GlassSiteOfferRow: View {
    let site: SearchSite
    let glass: Bool
    @State private var hovering = false
    var body: some View {
        HStack(spacing: 10) {
            GlassSiteIcon(site: site, glass: glass)
            Text("Search \(site.name)")
                .font(.system(size: 13))
                .foregroundStyle(glass ? Color.white : Palette.ink)
                .lineLimit(1)
            Spacer(minLength: 0)
            Text("Tab")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(glass ? Color.white.opacity(0.6) : Palette.muted)
                .padding(.horizontal, 6)
                .frame(height: 18)
                .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(glass ? Color.white.opacity(0.18) : Palette.hairline, lineWidth: 1))
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background {
            if hovering { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(glass ? Color.white.opacity(0.07) : Palette.hover) }
        }
        .onHover { hovering = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Search \(site.name), press Tab")
    }
}

private struct SearchFieldEntry: ViewModifier {
    let moves: Bool
    @State private var entered = false

    func body(content: Content) -> some View {
        let open = entered || Motion.instant
        return content
            .opacity(open ? 1 : 0)
            .scaleEffect(open || !moves ? 1 : 1.10)
            .offset(y: open || !moves ? 0 : 24)
            .blur(radius: open || !moves ? 0 : 4)
            .animation(Motion.timed(moves ? .spring(duration: 0.42, bounce: 0.04) : .easeOut(duration: 0.15)),
                       value: entered)
            .task { entered = true }
    }
}

private struct SearchFieldBackdrop: NSViewRepresentable {
    var cornerRadius: CGFloat? = nil

    func makeNSView(context: Context) -> Backdrop {
        let view = Backdrop()
        view.cornerRadius = cornerRadius
        view.material = .hudWindow
        view.blendingMode = .withinWindow
        view.state = .active
        view.appearance = NSAppearance(named: .darkAqua)
        view.alphaValue = 0.85
        view.wantsLayer = true
        view.layer?.masksToBounds = true
        return view
    }

    func updateNSView(_ view: Backdrop, context: Context) {}

    // Clip in AppKit so the effect can sample the page behind it.
    final class Backdrop: NSVisualEffectView {
        var cornerRadius: CGFloat?

        override func layout() {
            super.layout()
            layer?.cornerRadius = cornerRadius ?? Squircle.radius(for: bounds.size)
            layer?.cornerCurve = .continuous
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

/// How much black savannah's dark glass carries: the floating field and
/// the Search button over selected words, one shade so they match. Light
/// enough that the page shows through, dark enough that white reads on it.
enum DarkGlass {
    static let shade: Double = 0.42
    static var tint: Color { .black.opacity(shade) }

    /// How far a space's colour is taken toward black before it tints the
    /// glass: the colour is seen, but the glass stays smoke, and white
    /// reads on it.
    static let toward: CGFloat = 0.55

    /// In light mode the glass is frost, not smoke: tinted white, so it
    /// reads as light glass over a white page, with a soft shadow so it is
    /// still seen there.
    static let frost: Double = 0.45

    /// The glass's tint with a space's colour in it, the field's own look
    /// for every popup. Dark: the colour taken toward black, at the field's
    /// shade, or the field's smoke. Light: the colour taken toward white,
    /// at the frost's, or plain frost.
    static func tint(with colour: Color?, dark: Bool = true) -> Color {
        let base: NSColor = dark ? .black : .white
        let strength = dark ? shade : frost
        guard let colour, let rgb = NSColor(colour).usingColorSpace(.sRGB),
              let mixed = rgb.blended(withFraction: toward, of: base)
        else { return Color(nsColor: base.withAlphaComponent(strength)) }
        return Color(nsColor: mixed.withAlphaComponent(strength))
    }
}

/// A pane of the Mac's Liquid Glass behind the content, from macOS 26: in
/// dark mode its dark variant tinted darker still, so a white page behind
/// it reads as smoke, not as fog; in light mode white frost with a soft
/// shadow. Nothing before it, where the dark glass is drawn instead.
private struct FieldGlass<S: Shape>: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let on: Bool
    let shape: S
    var interactive = false

    /// How much black the glass carries.
    static var tint: Color { DarkGlass.tint }

    func body(content: Content) -> some View {
        if #available(macOS 26, *), on {
            let dark = scheme == .dark
            let glass = Glass.regular.tint(dark ? Self.tint : .white.opacity(DarkGlass.frost))
            content
                .glassEffect(interactive ? glass.interactive() : glass, in: shape)
                .shadow(color: .black.opacity(dark ? 0 : 0.12), radius: 18, y: 6)
        } else {
            content
        }
    }
}

extension OasisOmnibox {
    /// The centred field's caret and selection in its own colour, white on
    /// the glass, where Search's field draws them in its ink. Nothing for
    /// Search's own fields.
    static func style(_ editor: NSTextView, of field: NSTextField) {
        guard (field as? AddressField.Field)?.styled == true else { return }
        let ink = field.textColor ?? Palette.NS.ink
        editor.insertionPointColor = ink
        // On Liquid Glass the ink is the window's, and the address chosen
        // to type over is marked in the Mac's own selection colour.
        let white = ink.usingColorSpace(.deviceGray).map { $0.whiteComponent > 0.99 && $0.alphaComponent > 0.99 } ?? false
        editor.selectedTextAttributes = [
            .backgroundColor: white ? ink.withAlphaComponent(0.12) : NSColor.selectedTextBackgroundColor,
            .foregroundColor: ink,
        ]
    }
}

extension AddressField.Coordinator {
    /// The field editor is made for each editing, with the system's colours.
    func controlTextDidBeginEditing(_ note: Notification) {
        guard let field = note.object as? AddressField.Field,
              let editor = field.currentEditor() as? NSTextView else { return }
        OasisOmnibox.style(editor, of: field)
    }
}
