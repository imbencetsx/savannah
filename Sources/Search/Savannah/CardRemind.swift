import AppKit

/// The page's card cut, kept per window and handed to a stage that comes
/// in after it was given. CardClip cuts the stage it found once, as the card
/// changes; a stage SwiftUI built anew (the window's content rebuilt under a
/// card that stayed the same) was never cut, and its page showed square
/// corners until the card next moved.
@MainActor
enum CardRemind {
    private final class Cut {
        let card: (() -> CGSize)?
        let corner: CGFloat
        let squareTop: Bool
        init(card: (() -> CGSize)?, corner: CGFloat, squareTop: Bool) {
            self.card = card
            self.corner = corner
            self.squareTop = squareTop
        }
    }

    private static let cuts = NSMapTable<NSWindow, Cut>.weakToStrongObjects()

    /// The cut CardClip last gave the stage in this window.
    static func keep(_ window: NSWindow, card: (() -> CGSize)?, corner: CGFloat, squareTop: Bool) {
        cuts.setObject(Cut(card: card, corner: corner, squareTop: squareTop), forKey: window)
    }

    /// A stage just put in a window: cut as the window's card is.
    static func arrived(_ stage: NSView) {
        guard let window = stage.window, let cut = cuts.object(forKey: window) else { return }
        switch stage {
        case let panes as PaneStage: panes.clip(card: cut.card, corner: cut.corner)
        case let one as StageView: one.clip(card: cut.card, corner: cut.corner, squareTop: cut.squareTop)
        default: break
        }
    }
}
