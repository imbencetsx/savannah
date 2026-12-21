import AppKit
import SwiftUI

// [savannah] Settings in a native window of its own, as the Mac's System
// Settings: the sections in the Mac's own sidebar (Liquid Glass from macOS
// 26) with Find a setting in it, and
// the section itself as Search draws it, laid out as in a tab with no rail
// of its own and the Mac's switches. Browser's `tuning` hands over here
// from tagged lines; a page typed in the address bar, search://settings,
// still opens in a tab. A test run keeps Search's tab unless
// SEARCH_PROBE_SETTINGS_WINDOW is set, so Search's probes find Settings
// where they look for it.
@MainActor
enum SettingsWindow {
    static var on: Bool {
        if ProcessInfo.processInfo.environment["SEARCH_PROBE_SETTINGS_WINDOW"] != nil { return true }
        // Probes and unit tests keep Search's tab, which their checks read.
        return !Store.testing && NSClassFromString("XCTestCase") == nil
    }

    private static var window: SettingsNSWindow?
    private static weak var shownFor: Browser?

    static var isOpen: Bool { window?.isVisible == true }

    /// Browser.tuning, set: true when the window took it (opened, or
    /// brought forward). Put away, the window closes and any Settings tab
    /// is put away as before.
    static func take(_ browser: Browser, opening: Bool) -> Bool {
        guard on else { return false }
        guard opening else {
            window?.close()
            return false
        }
        show(browser)
        return true
    }

    private static func show(_ browser: Browser) {
        SettingsWindowModel.shared.page = browser.settingsPage
        let window = self.window ?? make()
        self.window = window
        if shownFor !== browser || window.contentViewController == nil {
            shownFor = browser
            let hosting = NSHostingController(rootView: SettingsWindowRoot(browser: browser, prefs: browser.prefs))
            hosting.sizingOptions = []
            let frame = window.frame
            window.contentViewController = hosting
            window.setFrame(frame, display: false)
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        // Find a setting takes the keys, as when Settings opens in a tab.
        browser.settingsFind += 1
    }

    private static func make() -> SettingsNSWindow {
        let window = SettingsNSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 920, height: 680),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView, .unifiedTitleAndToolbar],
            backing: .buffered, defer: false)
        window.title = "Settings"
        window.toolbarStyle = .unified
        // The section's name is in the page, large (SettingsHeroTop).
        window.titleVisibility = .hidden
        window.titlebarSeparatorStyle = .none
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 720, height: 460)
        window.tabbingMode = .disallowed
        window.collectionBehavior.insert(.fullScreenAuxiliary)
        window.center()
        window.setFrameAutosaveName("savannah.settings.window")
        return window
    }
}

/// ⌘W and Escape close it, as they close the Mac's own settings windows.
final class SettingsNSWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, event.charactersIgnoringModifiers == "w" {
            performClose(nil)
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func cancelOperation(_ sender: Any?) { performClose(nil) }
}

/// What the window shows: its section and what Find a setting holds. The
/// section is also what Settings opens on next (Browser.settingsPage).
@MainActor
final class SettingsWindowModel: ObservableObject {
    static let shared = SettingsWindowModel()
    @Published var page: SettingsPanel.Page = .general
    @Published var query = ""
}

private struct SettingsWindowRoot: View {
    @ObservedObject var browser: Browser
    @ObservedObject var prefs: Preferences
    @ObservedObject private var model = SettingsWindowModel.shared

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { model.query.isEmpty ? model.page : nil },
                                    set: { if let page = $0 { model.query = ""; model.page = page } })) {
                ForEach(Array(SettingsPanel.Page.blocks.enumerated()), id: \.offset) { _, block in
                    Section {
                        ForEach(block) { page in
                            Label(page.title, systemImage: page.icon)
                                .listItemTint(.monochrome)
                                .tag(page)
                        }
                    }
                }
            }
            .searchable(text: $model.query, placement: .sidebar, prompt: "Find a setting")
            .navigationSplitViewColumnWidth(min: 250, ideal: 270, max: 340)
        } detail: {
            SettingsPanel(browser: browser, prefs: prefs, asked: model.page.rawValue,
                          found: model.query.trimmingCharacters(in: .whitespaces).isEmpty ? nil : model.query)
                .environment(\.asTab, true)
                .environment(\.settingsInWindow, true)
                .navigationTitle(model.query.isEmpty ? model.page.title : "Settings")
                .toolbarBackground(.hidden, for: .windowToolbar)
        }
        .frame(minWidth: 720, minHeight: 460)
        .onChange(of: model.page) { _, page in browser.settingsPage = page }
    }
}

private struct SettingsInWindowKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Settings drawn in its own window (SettingsWindow).
    var settingsInWindow: Bool {
        get { self[SettingsInWindowKey.self] }
        set { self[SettingsInWindowKey.self] = newValue }
    }
}
