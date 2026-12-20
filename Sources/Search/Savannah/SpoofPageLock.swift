import AppKit
import WebKit

// [savannah] Spoof Mode's fullscreen lock on a page (SpoofLock in
// Spoof.swift): while it is on for the page, as in oasis, and whenever the
// tab shares its screen, the page is laid out at the display's full-screen
// size and drawn scaled down to fit what it is given, centred, with bars on
// the sides left over — as oasis did on Chromium.
// Whoever sizes the page keeps asking for the space it has; the page fits
// itself in it. The stored state and the two overrides are in PageView
// (Tab.swift); `sharingPage` keeps a shared page drawing in its window,
// unseen, as for a call (StageView).
extension PageView {
    var spoofLocked: Bool { spoofDisplay != nil }
    /// The display size the lock lays the page out at.
    var lockedSize: CGSize { spoofDisplay?.size ?? .zero }

    /// The frame asked for: kept, and the page fitted into it while locked.
    func lockFrame(_ newValue: NSRect) {
        lockSpace = newValue
        guard let spoofDisplay else { super.frame = newValue; return }
        fitLocked(spoofDisplay.size, in: newValue)
    }

    /// Search's own zoom for the page, held while the lock sets the scale.
    func lockZoom(_ newValue: CGFloat) {
        ownZoom = newValue
        if !spoofLocked { super.pageZoom = newValue }
    }

    /// The lock's display was fixed or released.
    func relock() {
        let space = lockSpace ?? super.frame
        if let spoofDisplay {
            fitLocked(spoofDisplay.size, in: space)
        } else {
            if super.frame != space { super.frame = space }
            if abs(super.pageZoom - ownZoom) > 0.001 { super.pageZoom = ownZoom }
        }
    }

    private func fitLocked(_ size: CGSize, in space: NSRect) {
        let fitted = SpoofLock.fit(size, in: space)
        if super.frame != fitted.frame { super.frame = fitted.frame }
        if abs(super.pageZoom - fitted.scale) > 0.001 { super.pageZoom = fitted.scale }
    }
}
