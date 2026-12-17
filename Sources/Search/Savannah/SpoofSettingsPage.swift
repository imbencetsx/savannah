import SwiftUI

/// Settings › Spoof Mode (ported from oasis): the websites it is on for,
/// each optionally with its subdomains, then every feature's switch and the
/// identity websites are told. Feature changes apply to open tabs at once;
/// adding or removing a website reloads its tabs.
struct SpoofSettingsPage: View {
    let browser: Browser
    @ObservedObject private var store = SpoofStore.shared
    @State private var adding = ""
    @FocusState private var addingFocused: Bool
    @AppStorage(ClipboardTypingSpeed.preferenceKey, store: Store.settings) private var typingSpeed = ClipboardTypingSpeed.defaultMultiplier
    var lit: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Text("Spoof Mode applies per website. Turn it on for the site you're on from the site card, the View menu or \(ShortcutStore.shared.key(for: "view.spoof")?.display ?? "its shortcut"); the page reloads in the new mode. Every frame of a selected website is covered. It is best effort: sites can still observe other signals.")
                .font(.system(size: 12))
                .foregroundStyle(Palette.muted)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 2)

            GroupBlock(title: "Websites", icon: "globe") {
                Card {
                    HStack(spacing: 8) {
                        TextField("Add a website, like example.com", text: $adding)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .focused($addingFocused)
                            .onSubmit(add)
                            .accessibilityLabel("Add a website")
                        Pill("Add", filled: SpoofSite.normalized(adding) != nil) { add() }
                            .disabled(SpoofSite.normalized(adding) == nil)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    if let current = currentHost, !store.applies(to: browser.active?.pageAddress) {
                        Rule()
                        SettingRow(icon: "plus.circle", title: "Add \(current)", detail: "The website in front") {
                            Pill("Add") { store.add(SpoofSite(host: current)) }
                        }
                    }
                    if store.sites.isEmpty {
                        Rule()
                        Text("No websites yet.")
                            .font(.system(size: 12))
                            .foregroundStyle(Palette.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                    }
                    ForEach(store.sites) { site in
                        Rule()
                        SiteLine(site: site, store: store)
                    }
                }
            }

            GroupBlock(title: "Features", icon: "theatermasks") {
                Card {
                    feature("spoof.stayActive", "person.crop.circle.badge.checkmark", "Stay active",
                            "Teams and the like keep showing you available",
                            "A small pointer move over the page now and then, and a real one from the app while your Mac is idle, so the site never sets you away. Only on websites Spoof Mode is on for.",
                            \.stayActive)
                    Rule()
                    feature("spoof.focus", "eye", "Focus & document visibility",
                            "The page is always visible and focused",
                            "Window blur and focus, visibility, page-lifecycle events and the pointer leaving the page are hidden. Focus moving between inputs still works.",
                            \.focusVisibility)
                    Rule()
                    feature("spoof.fullscreen", "arrow.up.left.and.arrow.down.right", "Fullscreen lock",
                            "The page always reports fullscreen; its events are hidden",
                            "Screen and window sizes follow the page area, so they never disagree. Real fullscreen requests still work.",
                            \.fullscreen)
                    Rule()
                    feature("spoof.keyboard", "keyboard", "Selective keyboard listener filtering",
                            "Keys pressed on the page reach it; ⌘, ⌃ and ⌥ shortcuts don't",
                            "Typing, Space, the arrows and a player's own keys (YouTube's C for captions) work as usual. Shortcuts held with ⌘, ⌃ or ⌥, modifier keys on their own and function keys stay hidden from the page.",
                            \.keyboard)
                    Rule()
                    feature("spoof.clipboard", "doc.on.clipboard", "Clipboard event protection",
                            "Copy, cut and paste events are hidden from page scripts",
                            "Copying and pasting still work.", \.clipboardEvents)
                    Rule()
                    feature("spoof.rightClick", "contextualmenu.and.cursorarrow", "Force enable right-click menu",
                            "Pages cannot block the context menu", nil, \.rightClick)
                    Rule()
                    feature("spoof.selection", "character.cursor.ibeam", "Text selection protection",
                            "Selecting text works everywhere; pages can't read the selection",
                            "user-select: none is relaxed on the clicked text, mouse-down cancellation is ignored, and selection APIs report an empty selection while the real one still works. Where you type, a page sees its caret as it is, so editors keep working.",
                            \.selection)
                    Rule()
                    feature("spoof.screenshare", "rectangle.on.rectangle", "Screenshare surface spoofing",
                            "Share this tab or a screen, reported as a full screen or a tab",
                            "On an HTTPS page, the share sheet offers this tab or an entire screen, and lets you report it as a Full screen or a Single tab. Entire screen needs Screen Recording permission.",
                            \.screenshare)
                    if store.settings.screenshare {
                        Rule()
                        feature("spoof.cursor", "cursorarrow.rays", "Screenshare cursor containment",
                                "The shared pointer parks inside the edge it left through",
                                "When the pointer leaves a shared tab, the stream shows it ~1 cm inside that edge; returning continues from there.",
                                \.screenshareCursor)
                    }
                    Rule()
                    feature("spoof.drm", "lock.shield", "DRM capability spoofing",
                            "Report the key systems the chosen browser and OS would have",
                            "Key systems WebKit really plays, like FairPlay for Safari, keep working.",
                            \.drm)
                }
            }

            GroupBlock(title: "Type Clipboard", icon: "keyboard.badge.ellipsis") {
                Card {
                    SettingRow(icon: "text.cursor", title: "Typing speed",
                               detail: "Edit › Type Clipboard (\(ShortcutStore.shared.key(for: "edit.typeClipboard")?.display ?? "")) types the clipboard into the focused field on a spoofed site",
                               more: ShortcutStore.shared.isChanged("edit.typeClipboard")
                                   ? "Any key or click stops typing."
                                   : "Press ⌘9 or ⌃⌘9 in a page field to start or stop typing. Any other key or click stops it too.",
                               wide: true) {
                        Segmented(options: [(0.5, "Slow"), (1.0, "Normal"), (2.0, "Fast"), (4.0, "Faster")],
                                  selection: $typingSpeed, wide: true)
                    }
                }
            }

            GroupBlock(title: "Identity", icon: "person.text.rectangle") {
                Card {
                    feature("spoof.os", "desktopcomputer", "OS & platform spoofing",
                            "The operating system websites are told", nil, \.osPlatform)
                    if store.settings.osPlatform {
                        Rule()
                        SettingRow(icon: "cpu", title: "Operating system", detail: "", wide: true) {
                            Segmented(options: SpoofPlatform.allCases.map { ($0, $0.name) },
                                      selection: binding(\.platform), wide: true)
                        }
                    }
                    Rule()
                    feature("spoof.browser", "safari", "Browser identity spoofing",
                            "User-Agent, navigator fields, Client Hints and window.chrome", nil, \.browserIdentity)
                    if store.settings.browserIdentity {
                        Rule()
                        SettingRow(icon: "macwindow", title: "Browser", detail: "", wide: true) {
                            Segmented(options: SpoofBrowser.allCases.map { ($0, $0.name.replacingOccurrences(of: "Google ", with: "").replacingOccurrences(of: "Microsoft ", with: "").replacingOccurrences(of: "Mozilla ", with: "").replacingOccurrences(of: "Apple ", with: "")) },
                                      selection: binding(\.browser), wide: true)
                        }
                    }
                    if let identity = store.settings.identity {
                        Rule()
                        Text(identity.userAgent)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(Palette.muted)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                    }
                }
            }
        }
    }

    private var currentHost: String? {
        guard let tab = browser.active, !tab.isBlank else { return nil }
        return SpoofSite.host(of: tab.pageAddress)
    }

    private func add() {
        guard let host = SpoofSite.normalized(adding) else { return }
        store.add(SpoofSite(host: host))
        adding = ""
    }

    private func binding<Value>(_ path: WritableKeyPath<SpoofSettings, Value>) -> Binding<Value> {
        Binding(get: { store.settings[keyPath: path] }, set: { store.settings[keyPath: path] = $0 })
    }

    private func feature(_ id: String, _ icon: String, _ title: String, _ detail: String, _ more: String?,
                         _ path: WritableKeyPath<SpoofSettings, Bool>) -> some View {
        SettingRow(icon: icon, title: title, detail: detail, more: more, lit: lit == id) {
            Switch(on: binding(path))
        }
        .id(id)
    }

    /// One website: its name, its subdomains switch, and Remove.
    private struct SiteLine: View {
        let site: SpoofSite
        @ObservedObject var store: SpoofStore
        @State private var hovering = false

        private var mark: some View {
            Image(systemName: "theatermasks.fill")
                .font(.system(size: 11))
                .foregroundStyle(Palette.muted)
                .frame(width: 26, height: 18)
        }

        private var name: some View {
            VStack(alignment: .leading, spacing: 2) {
                Text(site.host)
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .truncationMode(.middle)
                    .help(site.host)
                Text(site.includeSubdomains ? "and every subdomain" : "this host only")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Palette.muted)
                    .lineLimit(1)
            }
        }

        private var controls: some View {
            HStack(spacing: 10) {
                Text("Subdomains")
                    .font(.system(size: 11.5))
                    .foregroundStyle(Palette.muted)
                    .fixedSize()
                Switch(on: Binding(get: { site.includeSubdomains },
                                   set: { store.setIncludesSubdomains($0, for: site) }))
                    .environment(\.switchLabel, "Include subdomains of \(site.host)")
                Pill("Remove") { store.remove(site) }
                    .fixedSize()
                    .accessibilityLabel("Remove \(site.host)")
            }
        }

        /// The row's width, and what it needs to keep everything on one line.
        @State private var room: CGFloat = 0
        @State private var wants: CGFloat = 0
        @State private var controlsWidth: CGFloat = 0
        @State private var nameWidth: CGFloat = 0
        /// Stacked: the name on a line of its own, the controls under it.
        private var stacked: Bool { room > 0 && wants > room }

        /// The name at its widest, with either subtitle: what the row needs
        /// doesn't change as Subdomains is switched, so a switch flipped
        /// with Space never moves out from under the keys.
        private var widestName: some View {
            ZStack(alignment: .leading) {
                Text(site.host).font(.system(size: 13))
                Text("and every subdomain").font(.system(size: 11.5))
                Text("this host only").font(.system(size: 11.5))
            }
            .fixedSize()
            .hidden()
            .accessibilityHidden(true)
        }

        var body: some View {
            // Side by side where there is room; in a narrow window the
            // website's name has the line to itself and the controls keep
            // together under it, never broken a word at a time. One layout
            // that changes its axis, so the switch is the same switch in
            // both and keeps the keys.
            let layout = stacked
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                : AnyLayout(HStackLayout(spacing: 10))
            HStack(alignment: stacked ? .top : .center, spacing: 10) {
                mark
                layout {
                    name.fixedSize(horizontal: !stacked, vertical: true)
                    if !stacked { Spacer(minLength: 8) }
                    controls
                        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { controlsWidth = $0; need() }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(alignment: .leading) {
                widestName.onGeometryChange(for: CGFloat.self) { $0.size.width } action: { nameWidth = $0; need() }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(hovering ? Palette.hover : .clear)
            .onHover { hovering = $0 }
        }

        /// The mark, the name, the least gap and the controls, side by side.
        private func need() {
            guard nameWidth > 0, controlsWidth > 0 else { return }
            wants = 26 + 10 + nameWidth + 10 + 8 + 10 + controlsWidth
        }
    }
}
