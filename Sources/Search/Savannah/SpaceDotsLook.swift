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

/// The + for a new space among the dots: two short rounded strokes, crisper
/// than the symbol drawn this small, in the dots' grey. It takes part in
/// the row's magnification as the last of them, no bigger than a little
/// past its size, and pointed at it lies on a soft round ground.
struct SpacePlusMark: View {
    var hovering: Bool
    var magnify: CGFloat
    var muted: Color
    var ground: Color

    static let arm: CGFloat = 7.5
    static let stroke: CGFloat = 1.4
    static let groundSize: CGFloat = 20

    var body: some View {
        let ink = SpaceDotsLook.ink(current: false, hovering: hovering, muted: muted)
        ZStack {
            Circle()
                .fill(ground)
                .frame(width: Self.groundSize, height: Self.groundSize)
                .scaleEffect(hovering ? 1 : 0.5)
                .opacity(hovering ? 1 : 0)
            Capsule().fill(ink).frame(width: Self.arm, height: Self.stroke)
            Capsule().fill(ink).frame(width: Self.stroke, height: Self.arm)
                .rotationEffect(.degrees(hovering ? 90 : 0))
        }
        .scaleEffect(hovering ? 1.2 : min(magnify, 1.15))
        .frame(width: SpaceDotsLook.plusSlot, height: 26)
        .contentShape(Circle())
        .animation(.spring(response: 0.28, dampingFraction: 0.72), value: hovering)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: magnify)
    }
}

