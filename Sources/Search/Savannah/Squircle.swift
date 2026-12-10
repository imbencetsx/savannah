import SwiftUI

// Squircles, not pills (savannah). Apple's shapes are rounded rectangles
// with continuous corners, and so are savannah's: every `Capsule` in the
// app, Search's and savannah's alike, is drawn as one.
//
// This file's `Capsule` stands in for SwiftUI's inside the Search module,
// as a type of the module itself is found before one it imports, so none
// of Search's files need touching. Small shapes, a dot, a bar or a badge up
// to 18 points across, stay fully round, as a capsule that size is
// already a squircle; anything bigger keeps its corners to a share of its
// height, as Apple's buttons and fields do. To have SwiftUI's own
// capsule back anywhere, say `SwiftUI.Capsule`; to have it everywhere,
// delete this file.

struct Capsule: InsettableShape {
    /// Kept so Search's `Capsule(style:)` still reads; the corners are
    /// continuous whatever it asks for.
    var style: RoundedCornerStyle = .continuous
    private var inset: CGFloat = 0

    init(style: RoundedCornerStyle = .continuous) {
        self.style = style
    }

    func path(in rect: CGRect) -> Path {
        let box = rect.insetBy(dx: inset, dy: inset)
        guard box.width > 0, box.height > 0 else { return Path() }
        return RoundedRectangle(cornerRadius: Squircle.radius(for: box.size), style: .continuous).path(in: box)
    }

    func inset(by amount: CGFloat) -> Capsule {
        var shape = self
        shape.inset += amount
        return shape
    }
}

enum Squircle {
    /// Up to this across, fully round.
    static let round: CGFloat = 18
    /// How much of the height past `round` the corner grows by.
    static let share: CGFloat = 0.18

    /// The corner for a shape of this size: half its short side while it
    /// is small, then growing slowly with it (a 38-point button about 13,
    /// a 76-point field about 19).
    static func radius(for size: CGSize) -> CGFloat {
        let short = min(size.width, size.height)
        guard short > round else { return short / 2 }
        return min(short / 2, round / 2 + (short - round) * share)
    }

    /// A rounded rectangle with Apple's continuous corners.
    static func shape(_ radius: CGFloat) -> RoundedRectangle {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
    }
}
