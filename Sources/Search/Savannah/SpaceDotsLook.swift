import SwiftUI

// Spaces as dots, plain (savannah): with Settings › Spaces › Other spaces
// as dots, Search draws the other spaces as dots in their colours, the one
// on screen as its icon in its colour, and a dot pointed at turns into its
// icon. Here every dot is the same quiet grey, the space on screen a small
// icon in the ink of the doors beside it, and pointing at a dot magnifies
// it the way the Dock does, its neighbours a little less: the row reads as
// a place, not a palette. The + for a new space is small among them. The dot's name still comes up beside it
// (SpaceTip), and a held ⌃ still shows the numbers.

enum SpaceDotsLook {
    /// The icon of the space on screen, among the dots.
    static let currentIconSize: CGFloat = 10
    /// The + after them, for a new space: small, in a narrow place.
    static let plusSize: CGFloat = 8
    static let plusSlot: CGFloat = 18
    /// How much a dot grows, by how far it is from the one pointed at.
    static let magnification: [CGFloat] = [2.0, 1.4, 1.12]

    static func scale(_ index: Int, pointed: Int?) -> CGFloat {
        guard let pointed else { return 1 }
        let distance = abs(index - pointed)
        return distance < magnification.count ? magnification[distance] : 1
    }

    /// The icon or dot's colour: none of the space's own.
    static func ink(current: Bool, hovering: Bool, muted: Color) -> Color {
        current ? Palette.ink.opacity(0.85) : hovering ? Palette.ink.opacity(0.7) : muted
    }
}
