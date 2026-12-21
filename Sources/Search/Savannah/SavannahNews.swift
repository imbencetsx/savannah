import Foundation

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
                  "Intel Macs have a download of their own, with Chromium in it.",
                  "savannah updates itself: Restart to Update is all there is to do.",
                  "Sidebar text turns dark on a light space, so it always reads.",
                  "The note that a site is sharing your screen is on Liquid Glass.",
                  "⌘Q asks for a second press, so a slip doesn't close every window.",
              ],
              highlights: [
                  .init(symbol: "photo.on.rectangle", title: "Settings you can see",
                        text: "Large photographs of the browser, in light and dark, and the Mac's own controls."),
                  .init(symbol: "video", title: "Calls in Chromium tabs",
                        text: "Sites can ask for your microphone, your camera and your screen."),
                  .init(symbol: "drop", title: "Liquid Glass throughout",
                        text: "The sidebar, the address field and everything that pops up, tuned for each space."),
                  .init(symbol: "theatermasks", title: "Spoof Mode",
                        text: "Turned on for a site, it keeps the site from telling when you look away."),
                  .init(symbol: "magnifyingglass", title: "A floating address field",
                        text: "⌘T and ⌘L bring it up over the page, and no tab is made until you go somewhere."),
              ]),
    ]

    /// Every release's notes, newest first.
    static let notes: [WhatsNew.Notes] = [
        .init(version: "2026.12.21", date: "21 December 2026",
              headline: "savannah's first release: a quiet Mac browser on Liquid Glass.",
              new: [
                  "Settings in a window of its own, opening each section on a large picture of the browser.",
                  "Chromium or WebKit, chosen in Settings › General, with your extensions in both.",
                  "Microphone, camera and screen sharing in Chromium tabs.",
                  "Spoof Mode, website by website, and typing the clipboard where pasting is blocked.",
                  "A floating address field for ⌘T and ⌘L, and a panel of the site's switches under the address bar.",
                  "Liquid Glass on the sidebar and on everything that pops up, with its own tuning for each space.",
                  "Arc mode, tab groups, a glowing tab highlight and hover cards in the sidebar.",
                  "Updates from savannah's own releases, for Apple silicon and Intel.",
              ],
              better: [
                  "Settings uses the Mac's own switches, menus and buttons.",
                  "Sidebar text follows what really shows through the glass.",
                  "Large headings in a soft, inflated serif, as in the welcome.",
              ],
              fixed: []),
    ]

    /// The card's words: short, the details are a click away.
    static let cardTitle = "\(BrowserBrand.name) is up to date"
    static let cardLines = ["New pictures and controls in Settings.", "Calls and screen sharing in Chromium tabs."]

    /// Settings › What's New's heading: the name and the day.
    static func heading(_ release: WhatsNew.Release) -> String {
        guard let date = notes.first(where: { $0.version == release.version })?.date else { return BrowserBrand.name }
        return "\(BrowserBrand.name), \(date)"
    }
}
