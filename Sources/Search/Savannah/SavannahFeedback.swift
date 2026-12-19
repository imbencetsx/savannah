import Foundation

// [savannah] Send Feedback (the Help menu, ⌘⇧F, Settings › About) opens a
// new issue on savannah's GitHub, its build already in it, rather than an
// email to Search's makers, who don't make savannah. Nothing is sent: the
// person reads it and submits it themselves.
enum SavannahFeedback {
    static var issue: URL {
        var page = URLComponents(string: "https://github.com/\(SavannahUpdates.repo)/issues/new")!
        page.queryItems = [
            URLQueryItem(name: "body", value: "\n\n—\n\(BrowserBrand.name) \(Updater.version), build \(Updater.build), macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"),
        ]
        return page.url!
    }
}
