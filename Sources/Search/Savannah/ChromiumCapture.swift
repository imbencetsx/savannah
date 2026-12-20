import CefKit
import Foundation
import WebKit

/// A Chromium page asking for the camera or the microphone: asked on the
/// card a WebKit page's question goes on, and remembered per site the same
/// way (CaptureChoices), so a site allowed in one engine is allowed in the
/// other. Without it CefSwift's default refused every request out of hand:
/// Instagram's calls said the microphone wasn't allowed, and nothing asked.
@MainActor
enum ChromiumCapture {
    /// What a request asks for, as WebKit names it; nil for anything else
    /// (location, notifications, the screen…), which is still refused.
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
        guard let browser = tab.delegate as? Browser, !tab.agent,
              let type = type(of: request.kinds), let site = site(of: request.origin) else { return .deny }
        let shy = tab.shy
        if !shy, let remembered = remembered(type, site: site) { return remembered ? .allow : .deny }
        let key = "\(site)|\(type.rawValue)"
        let revision = CaptureChoices.revision(for: "capture." + key)
        let card = Browser.CaptureAsk(host: request.origin.host() ?? site, wants: wants(type, site: site, shy: shy))
        let pending = Pending()
        let granted: Bool = await withTaskCancellationHandler {
            await withCheckedContinuation { (done: CheckedContinuation<Bool, Never>) in
                let answer: (WKPermissionDecision) -> Void = { [weak pending] decision in
                    guard let pending, !pending.answered else { return }
                    pending.answered = true
                    done.resume(returning: decision == .grant)
                }
                pending.answer = answer
                let show = { [weak browser, weak tab] in
                    guard let browser, let tab else { return answer(.deny) }
                    browser.showCaptureCard(card, for: tab, key: key, revision: revision,
                                            media: (type, site, shy), decisionHandler: answer)
                }
                if browser.activeID == tab.id {
                    show()
                } else {
                    browser.heldDialogs[tab.id, default: []].append(HeldQuestion(show: show, drop: { answer(.deny) }))
                }
            }
        } onCancel: {
            // Chromium took the question back (the page went away): its card
            // goes, and a question still held answers no.
            Task { @MainActor [weak browser, weak tab] in
                if let browser, let tab { browser.settleCapture(for: tab) }
                pending.answer?(.deny)
            }
        }
        return granted ? .allow : .deny
    }

    /// A question's answer, given once: by the card, by its tab going, or by
    /// Chromium taking the question back.
    @MainActor private final class Pending {
        var answered = false
        var answer: ((WKPermissionDecision) -> Void)?
    }
}
