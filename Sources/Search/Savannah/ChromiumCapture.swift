import CefKit
import Foundation
import WebKit

/// A Chromium page asking for the camera, the microphone or the screen: asked on the
/// card a WebKit page's question goes on, and remembered per site the same
/// way (CaptureChoices), so a site allowed in one engine is allowed in the
/// other. Without it CefSwift's default refused every request out of hand:
/// Instagram's calls said the microphone wasn't allowed, and nothing asked.
@MainActor
enum ChromiumCapture {
    /// What a request asks for, as WebKit names it; nil for anything else
    /// (location, notifications…), which is still refused.
    nonisolated static func type(of kinds: CefPermissionRequest.Kinds) -> WKMediaCaptureType? {
        let media = kinds.intersection([.camera, .microphone])
        guard !media.isEmpty, kinds.subtracting([.camera, .microphone, .cameraPanTiltZoom]).isEmpty else { return nil }
        if media == .camera { return .camera }
        if media == .microphone { return .microphone }
        return .cameraAndMicrophone
    }

    /// "scheme://host[:port]", as the site's answers are kept.
    static func site(of origin: URL) -> String? {
        guard let scheme = origin.scheme, let host = origin.host(), !host.isEmpty else { return nil }
        return Browser.origin(scheme, host, origin.port ?? 0)
    }

    /// What the card says it wants: only the device not already allowed.
    static func wants(_ type: WKMediaCaptureType, site: String, shy: Bool) -> String {
        switch type {
        case .camera: return "camera"
        case .microphone: return "microphone"
        default:
            if !shy, CaptureChoices.mediaDecision(.camera, origin: site) == true { return "microphone" }
            if !shy, CaptureChoices.mediaDecision(.microphone, origin: site) == true { return "camera" }
            return "camera and microphone"
        }
    }

    /// The site's remembered answer; nil when it has to be asked.
    static func remembered(_ type: WKMediaCaptureType, site: String) -> Bool? {
        switch type {
        case .camera: return CaptureChoices.mediaDecision(.camera, origin: site)
        case .microphone: return CaptureChoices.mediaDecision(.microphone, origin: site)
        default:
            if CaptureChoices.combinedBlocked(origin: site) { return false }
            if CaptureChoices.combinedAllowed(origin: site) { return true }
            return nil
        }
    }

    /// The answer for a tab's Chromium page. Asked over its own page only:
    /// a tab behind waits until you go to it, as a WebKit page's question.
    static func decide(_ request: CefPermissionRequest, in tab: Tab) async -> CefPermissionDecision {
        guard let browser = tab.delegate as? Browser, !tab.agent else { return .deny }
        if allowedOutright(request.kinds) { return .allow }
        if let sound = screen(of: request.kinds) { return await shareScreen(request, sound: sound, in: tab, browser) }
        guard let type = type(of: request.kinds), let site = site(of: request.origin) else { return .deny }
        let shy = tab.shy
        if !shy, let remembered = remembered(type, site: site) { return remembered ? .allow : .deny }
        let key = "\(site)|\(type.rawValue)"
        let revision = CaptureChoices.revision(for: "capture." + key)
        let card = Browser.CaptureAsk(host: request.origin.host() ?? site, wants: wants(type, site: site, shy: shy))
        let granted = await ask(in: tab, browser) { browser, tab, answer in
            browser.showCaptureCard(card, for: tab, key: key, revision: revision, media: (type, site, shy),
                                    decisionHandler: { answer($0 == .grant) })
        } takenBack: { browser, tab in
            browser.settleCapture(for: tab)
        }
        return granted ? .allow : .deny
    }

    /// What a WebKit page does without asking: several downloads from one
    /// page. Chromium asks before a page's second download, and with nothing
    /// answering it every file after the first was dropped.
    nonisolated static func allowedOutright(_ kinds: CefPermissionRequest.Kinds) -> Bool {
        kinds == .multipleDownloads
    }

    /// Whether a request is for the screen (getDisplayMedia), and with the
    /// Mac's sound; nil for any other.
    nonisolated static func screen(of kinds: CefPermissionRequest.Kinds) -> Bool? {
        guard kinds.contains(.screenCapture), kinds.subtracting([.screenCapture, .systemAudioCapture]).isEmpty else { return nil }
        return kinds.contains(.systemAudioCapture)
    }

    /// The screen, asked every time and never kept, as a WebKit page's is.
    /// Chromium, given it, shares the whole screen: it shows no picker of
    /// its own and takes no window from savannah, so the card offers only
    /// that (CaptureAsk.wholeScreen). macOS asks once for Screen Recording.
    private static func shareScreen(_ request: CefPermissionRequest, sound: Bool, in tab: Tab,
                                    _ browser: Browser) async -> CefPermissionDecision {
        let host = request.origin.host() ?? "This page"
        let granted = await ask(in: tab, browser) { browser, tab, answer in
            let up = browser.showScreenCard(for: tab, host: host, sound: sound) { decision in
                // A test run's card answers 0 to keep the system picker shut;
                // Chromium has none, and a test run's screen is its fake.
                let decision = Store.testing ? (Browser.displayAnswered ?? 0) : decision
                answer(decision != 0)
            }
            if !up { answer(false) }
        } takenBack: { browser, tab in
            browser.cancelScreenCard(for: tab)
        }
        return granted ? .allow : .deny
    }

    /// A card put up over the tab now, or when you go to it, and its answer.
    private static func ask(in tab: Tab, _ browser: Browser,
                            show: @escaping @MainActor (Browser, Tab, @escaping (Bool) -> Void) -> Void,
                            takenBack: @escaping @MainActor (Browser, Tab) -> Void) async -> Bool {
        let pending = Pending()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
                let answer: (Bool) -> Void = { [weak pending] granted in
                    guard let pending, !pending.answered else { return }
                    pending.answered = true
                    done.resume(returning: granted)
                }
                pending.answer = answer
                let up = { [weak browser, weak tab] in
                    guard let browser, let tab else { return answer(false) }
                    show(browser, tab, answer)
                }
                if browser.activeID == tab.id {
                    up()
                } else {
                    browser.heldDialogs[tab.id, default: []].append(HeldQuestion(show: up, drop: { answer(false) }))
                }
            }
        } onCancel: {
            // Chromium took the question back (the page went away): its card
            // goes, and a question still held answers no.
            Task { @MainActor [weak browser, weak tab] in
                if let browser, let tab { takenBack(browser, tab) }
                pending.answer?(false)
            }
        }
    }

    /// A question's answer, given once: by the card, by its tab going, or by
    /// Chromium taking the question back.
    @MainActor private final class Pending {
        var answered = false
        var answer: ((Bool) -> Void)?
    }
}
