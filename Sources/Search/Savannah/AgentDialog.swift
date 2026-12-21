import AppKit
import CefKit

/// A page's alert, confirm, prompt or "leave this page?" in a Chromium tab
/// an agent drives. The agent may answer it (`savannah browse dialog`); you
/// may too, if you are looking at the tab. In a tab out of sight nothing is
/// put over your window: a sheet there would be about a page you can't see,
/// and in a window that isn't on screen it would hold up the whole browser.
@MainActor
final class AgentDialog {
    private static var open = [UUID: AgentDialog]()

    private let shown: Bool
    private var answer: CheckedContinuation<CefJavaScriptDialogResponse, Never>?
    private var given: CefJavaScriptDialogResponse?
    private var sheet: Task<Void, Never>?

    private init(shown: Bool) { self.shown = shown }

    private func finish(_ response: CefJavaScriptDialogResponse) {
        guard given == nil else { return }
        given = response
        sheet?.cancel()
        answer?.resume(returning: response)
        answer = nil
    }

    /// What the agent or you answered. `present` puts the usual sheet up.
    static func ask(_ tab: UUID, in window: NSWindow?, visible: Bool,
                    present: @escaping @MainActor (NSWindow?) async -> CefJavaScriptDialogResponse) async -> CefJavaScriptDialogResponse {
        let dialog = AgentDialog(shown: visible)
        open[tab]?.finish(.dismiss)
        open[tab] = dialog
        defer { if open[tab] === dialog { open[tab] = nil } }
        if visible {
            dialog.sheet = Task { [weak dialog] in
                let response = await present(window)
                dialog?.finish(response)
            }
        }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { waiting in
                if let given = dialog.given { waiting.resume(returning: given) } else { dialog.answer = waiting }
            }
        } onCancel: {
            Task { @MainActor in dialog.finish(.dismiss) }
        }
    }

    /// The agent's answer. A moment's wait, as Chromium tells of a dialog
    /// just before the app is asked to show it.
    static func reply(_ tab: UUID, accept: Bool, text: String?) async -> Bool {
        for _ in 0..<20 where open[tab] == nil { try? await Task.sleep(for: .milliseconds(25)) }
        guard let dialog = open[tab] else { return false }
        dialog.finish(accept ? .accept(text: text ?? "") : .dismiss)
        return true
    }

    /// Nobody is left to answer one you were never shown.
    static func abandon(_ tab: UUID) {
        if let dialog = open[tab], !dialog.shown { dialog.finish(.dismiss) }
    }
}

extension ChromiumPage {
    private var inSight: Bool { view.window?.isVisible == true && !view.isHiddenOrHasHiddenAncestor }

    func page(_ page: CefPage, runJavaScriptDialog dialog: CefJavaScriptDialog) async -> CefJavaScriptDialogResponse {
        guard let tab, SavannahDeveloper.drives(tab) else { return await CefDialogPresenter.present(dialog, in: view.window) }
        let given = await AgentDialog.ask(tab.id, in: view.window, visible: inSight) { await CefDialogPresenter.present(dialog, in: $0) }
        // A prompt accepted without words keeps the page's own.
        if case .accept(let text) = given, text.isEmpty, dialog.kind == .prompt { return .accept(text: dialog.defaultPromptText) }
        return given
    }

    func page(_ page: CefPage, confirmLeavingPage isReload: Bool) async -> Bool {
        guard let tab, SavannahDeveloper.drives(tab) else {
            return await CefDialogPresenter.confirmLeaving(isReload: isReload, in: view.window)
        }
        let given = await AgentDialog.ask(tab.id, in: view.window, visible: inSight) {
            await CefDialogPresenter.confirmLeaving(isReload: isReload, in: $0) ? .accept(text: "") : .dismiss
        }
        if case .accept = given { return true }
        return false
    }
}
