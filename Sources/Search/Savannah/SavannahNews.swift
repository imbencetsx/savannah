import SwiftUI

// [savannah] What's New, savannah's own: the card after an update, Settings ›
// What's New and every version's notes tell of savannah's releases, not
// Search's. Search's lists stay in WhatsNew.swift for its merges and tests,
// and are never shown.
//
// Before `./savannah.sh release`, add the release at the top of both lists,
// named by its day, "2026.12.21" (a second one that day: "2026.12.21.1").
// savannah keeps Search's version number, so the day is what tells a new
// release from the one whose card was already seen. SavannahNewsTests holds
// the two lists together.

enum SavannahNews {
    /// Newest first: the card is due once for each, and Settings › What's
    /// New shows the first.
    static let releases: [WhatsNew.Release] = [
        .init(version: "2026.12.21",
              settings: ["general.engine", "window.glass", "look.arc", "sidebar.sizing"],
              lines: [
                  "Chromium when a site needs it, with your extensions.",
                  "Intel Macs have a download of their own.",
                  "Arc mode: the page on a card, the tabs beside it.",
                  "Select words on a page to look them up.",
                  "It keeps itself up to date from here on.",
              ],
              highlights: [
                  .init(symbol: "drop", title: "Made of Liquid Glass",
                        text: "The sidebar, the address field and everything that pops up. Each space has its own colour and glass."),
                  .init(symbol: "magnifyingglass", title: "One field to go anywhere",
                        text: "⌘T and ⌘L bring it up over the page. No tab is made until you go somewhere."),
                  .init(symbol: "theatermasks", title: "Spoof Mode",
                        text: "Turned on for a site, it keeps the site from telling when you look away."),
                  .init(symbol: "video", title: "Calls, in Chromium too",
                        text: "Sites can ask for your microphone, your camera and your screen."),
                  .init(symbol: "photo.on.rectangle", title: "Settings you can see",
                        text: "Each choice is a real picture of the browser, in light and dark."),
              ]),
    ]

    /// Every release's notes, newest first.
    static let notes: [WhatsNew.Notes] = [
        .init(version: "2026.12.21", date: "21 December 2026",
              headline: "The very first release: a quiet Mac browser on Liquid Glass.",
              new: [
                  "Settings in a window of its own, with the Mac's own controls and large pictures of the browser.",
                  "Chromium or WebKit, chosen in Settings › General, with your extensions in both.",
                  "Microphone, camera and screen sharing in Chromium tabs.",
                  "Spoof Mode, website by website, and typing the clipboard where pasting is blocked.",
                  "A floating address field for ⌘T and ⌘L, and a panel of the site's switches under the address bar.",
                  "Liquid Glass on the sidebar and on everything that pops up, with its own tuning for each space.",
                  "Arc mode, tab groups, a glowing tab highlight and hover cards in the sidebar.",
                  "Updates from savannah's own releases, for Apple silicon and Intel.",
              ],
              better: [],
              fixed: []),
    ]

    /// The very first release, which introduces the browser rather than
    /// listing changes: its card and page say hello, over a picture.
    static let first = "2026.12.21"
    static func isFirst(_ release: WhatsNew.Release) -> Bool { release.version == first }

    /// The card's words: short, the details are a click away.
    static let cardTitle = "Say hello to \(BrowserBrand.name)"
    static let cardLines = ["A quiet Mac browser on Liquid Glass.", "This is its very first release."]

    /// A Settings section's name; What's New greets with the first release.
    static func title(_ page: SettingsPanel.Page) -> String {
        guard page == .whatsNew, let release = releases.first, isFirst(release) else { return page.title }
        return "Say hello to \(BrowserBrand.name)"
    }

    /// Settings › What's New's heading, the release and its day, and the
    /// line under it.
    static func heading(_ release: WhatsNew.Release) -> String {
        let name = isFirst(release) ? "The first release" : BrowserBrand.name
        guard let date = notes.first(where: { $0.version == release.version })?.date else { return name }
        return "\(name), \(date)"
    }

    static func intro(_ release: WhatsNew.Release) -> String {
        isFirst(release) ? "A quiet Mac browser on Liquid Glass, and a few things to meet it by." : "What changed, and nothing to decide."
    }
}

/// The first release's picture, on its card.
struct SavannahNewsPicture: View {
    let release: WhatsNew.Release

    var body: some View {
        if SavannahNews.isFirst(release), Showcases.url("hello", dark: false) != nil {
            Showcase(name: "hello")
                .aspectRatio(SettingsHero.shape, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
        }
    }
}
