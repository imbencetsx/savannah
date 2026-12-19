import CoreGraphics
import Foundation

// How far the page's card sits from the window's edges and from the column
// (savannah): Search's 8 points, or a thinner border, from Settings ›
// Page border. Search's Metrics.cardGap asks here; the card's corner
// follows, so the corners still nest.
enum CardGap {
    static let key = "window.card.gap"
    /// Search's own.
    static let standard: CGFloat = 8

    static let choices: [(name: String, points: CGFloat)] = [("Standard", 8), ("Small", 5), ("Thin", 3)]

    static var points: CGFloat {
        guard let stored = Store.settings.object(forKey: key) as? Double, stored.isFinite else { return standard }
        return CGFloat(min(max(stored, 0), standard))
    }

    static func set(_ points: CGFloat) {
        Store.settings.set(Double(points), forKey: key)
    }
}
