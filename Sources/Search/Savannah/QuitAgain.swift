import AppKit

// [savannah] ⌘Q asks for a second ⌘Q, as Chrome does: the first puts up
// "Press ⌘Q again to quit" in the window in front and the second, while
// it is up, quits. A held ⌘Q (its repeats) never counts as the second.
// Quit chosen from the menu with the pointer, the Dock's Quit, a logout
// and an Apple event quit at once: they never come through here as a key.
// With Confirm before quitting on, its question asks instead. Settings ›
// Browser turns it off. App.swift's Quit item asks `allows` from one line.
@MainActor
enum QuitAgain {
    nonisolated static let key = "quit.twice"
    /// How long the first ⌘Q waits for the second: as long as its line is up.
    static let window: TimeInterval = 1.7

    /// On unless turned off.
    static var wanted: Bool {
        get { Store.settings.object(forKey: key) as? Bool ?? true }
        set { Store.settings.set(newValue, forKey: key) }
    }

    /// When the first ⌘Q came, while it waits for the second.
    private(set) static var armed: Date?

    /// Whether this Quit goes ahead; when it doesn't, the first ⌘Q of two
    /// has put its line up.
    static func allows(_ event: NSEvent? = NSApp.currentEvent, now: Date = Date()) -> Bool {
        let key = event?.type == .keyDown
        if key, event?.isARepeat == true { return false }
        let line = Browsers.front.flatMap { $0.window?.isVisible == true ? $0 : nil }
        switch decide(wanted: wanted, confirms: Store.settings.bool(forKey: Preferences.confirmQuitKey),
                      key: key, shown: line != nil && !NSApp.isHidden, armed: armed, now: now) {
        case .quit:
            armed = nil
            return true
        case .arm:
            armed = now
            line?.announce("Press ⌘Q again to quit")
            return false
        }
    }

    enum Answer: Equatable { case quit, arm }

    /// What a Quit does: a key's first of two arms, its second while armed
    /// quits; anything not a key, or with nowhere to say so, quits.
    nonisolated static func decide(wanted: Bool, confirms: Bool, key: Bool, shown: Bool,
                                   armed: Date?, now: Date) -> Answer {
        guard wanted, !confirms, key, shown else { return .quit }
        if let armed, now.timeIntervalSince(armed) >= 0, now.timeIntervalSince(armed) <= window { return .quit }
        return .arm
    }
}
