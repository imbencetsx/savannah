import SwiftUI

// [savannah] Reload Every, from a tab's right-click menu, as Dia has it: the
// page loads again every so many minutes, for a dashboard, a score or a
// queue left open. Not a page asleep, which stays asleep; not one still
// loading; and never one with something typed into it, which would be lost.
// For as long as the tab is open, this launch. Hooked into TabMenu.

@MainActor
final class ReloadEvery: ObservableObject {
    static let shared = ReloadEvery()
    /// The choices, in minutes.
    static let choices = [1, 5, 15, 30, 60]

    /// How often each tab reloads, in minutes, for those that do.
    @Published private(set) var minutes: [Tab.ID: Int] = [:]
    private var timers: [Tab.ID: Timer] = [:]

    /// How often the tab reloads, in minutes; nil when it doesn't.
    func every(_ tab: Tab) -> Int? { minutes[tab.id] }

    /// The tab reloads every that many minutes from now, or no longer.
    func set(_ tab: Tab, to every: Int?) {
        let id = tab.id
        timers.removeValue(forKey: id)?.invalidate()
        minutes[id] = every
        guard let every else { return }
        timers[id] = Timer.scheduledTimer(withTimeInterval: TimeInterval(every * 60), repeats: true) { [weak self, weak tab] _ in
            MainActor.assumeIsolated {
                guard let tab else { self?.forget(id); return }
                Self.tick(tab)
            }
        }
    }

    /// Its time come: the page again, unless that would lose something or
    /// wake it.
    static func tick(_ tab: Tab) {
        guard reloads(asleep: tab.built == nil, loading: tab.nav.loading) else { return }
        tab.unsaved { typed in
            guard !typed else { return }
            Task { @MainActor in tab.reload() }
        }
    }

    /// Whether a page in that state is reloaded when its time comes.
    static func reloads(asleep: Bool, loading: Bool) -> Bool { !asleep && !loading }

    private func forget(_ id: Tab.ID) {
        timers.removeValue(forKey: id)?.invalidate()
        minutes[id] = nil
    }

    /// A choice as the menu says it.
    static func name(_ minutes: Int) -> String {
        switch minutes {
        case 1: "1 Minute"
        case 60: "1 Hour"
        default: "\(minutes) Minutes"
        }
    }
}

/// The tab menu's Reload Every, with the choice it has ticked.
struct ReloadEveryMenu: View {
    @ObservedObject var tab: Tab
    @ObservedObject private var reloading = ReloadEvery.shared

    var body: some View {
        Menu("Reload Every") {
            ForEach(ReloadEvery.choices, id: \.self) { minutes in
                Toggle(ReloadEvery.name(minutes), isOn: Binding(
                    get: { reloading.every(tab) == minutes },
                    set: { on in reloading.set(tab, to: on ? minutes : nil) }
                ))
            }
            if reloading.every(tab) != nil {
                Divider()
                Button("Stop Reloading") { reloading.set(tab, to: nil) }
            }
        }
        .disabled(!tab.isWeb)
    }
}
