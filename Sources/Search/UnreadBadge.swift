import SwiftUI

/// What a page says is waiting for you, read off the front of its title the
/// way WhatsApp, Messenger, Facebook, X and Discord put it there: "(3)
/// WhatsApp", "(12+) …". A pin shows its icon and never its title, so on a
/// pin the count was only to be had by holding the pointer over it, while
/// the same page in a row said it plainly.
///
/// Only a count at the very front, in brackets: a number further along is
/// as likely to be a year ("Dune (2021) - IMDb") as anything waiting.
enum Unread {
    enum Presentation { // [savannah]
        // [savannah] begin
        case unchanged, hidden, badge
    }
        // [savannah] end

    // [savannah] begin
    static func presentation(for host: String?) -> Presentation {
        guard let host = host?.lowercased() else { return .unchanged }
        if host == "youtube.com" || host.hasSuffix(".youtube.com") || host == "youtu.be" { return .hidden }
        if host == "instagram.com" || host.hasSuffix(".instagram.com") { return .badge }
        return .unchanged
    }
    // [savannah] end

    // [savannah] begin
    static func title(_ title: String, host: String?) -> String {
        guard presentation(for: host) != .unchanged, count(in: title) != nil,
              let close = title.firstIndex(of: ")") else { return title }
        let name = title[title.index(after: close)...].trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? title : name
    }
    // [savannah] end

    /// The count as the badge shows it, nil for none: "3", "12+", "99+".
    static func count(in title: String) -> String? {
        let title = title.trimmingCharacters(in: .whitespaces)
        guard title.hasPrefix("("), let close = title.firstIndex(of: ")") else { return nil }
        var inside = title[title.index(after: title.startIndex)..<close].trimmingCharacters(in: .whitespaces)
        let more = inside.hasSuffix("+")
        if more { inside.removeLast() }
        guard (1...5).contains(inside.count), inside.allSatisfy({ $0.isASCII && $0.isNumber }),
              let n = Int(inside), n > 0
        else { return nil }
        if n > 99 { return "99+" }
        return more ? "\(n)+" : "\(n)"
    }
}

/// The count, hung from the top right of a pin's icon as an app's hangs from
/// its icon in the Dock: centred on the icon's corner, wherever the icon sits
/// in its square. Hung from the square's corner instead, it floated off on
/// its own over a wide square, far from the icon it spoke for. Red, so a
/// glance along the pins finds it; ringed in the square's own grey, so it
/// stands clear of the icon it overlaps; drawn only, so a click on it is a
/// click on the pin.
///
/// Hung with `.unreadBadge(_:icon:ring:)` on the icon's frame.
struct UnreadBadge: View {
    let count: String
    /// The icon it hangs from, which it is drawn to.
    var icon: CGFloat = 16
    /// The square's ground, for the ring on a badge over an icon. [savannah]
    var ring: Color? = nil

    var body: some View {
        Text(count)
            .font(.system(size: max(9, icon * 0.5), weight: .semibold).monospacedDigit()) // [savannah]
            .foregroundStyle(.white)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 4) // [savannah]
            .frame(minWidth: 14, minHeight: 14) // [savannah]
            // Its own size, whatever it is offered: hung from a point, it
            // was offered none, and "97" spilled out of a one-digit circle.
            .fixedSize()
            .background(Color(red: 0.74, green: 0.18, blue: 0.20), in: Capsule()) // [savannah]
            .background {
                if let ring { Capsule().fill(ring).padding(-1.5) }
            }
            // [savannah] Search's line taken out here
            .allowsHitTesting(false)
            .accessibilityLabel(Text("\(count) unread"))
    }
}

extension View {
    /// `count`'s badge with its middle on this view's top right corner, a
    /// touch outside it: hung from a point there, not by alignment guides,
    /// which an overlay here ignored and so drew the badge over the middle
    /// of the icon, hiding it. Nil, none.
    func unreadBadge(_ count: String?, icon: CGFloat, ring: Color?) -> some View {
        overlay(alignment: .topTrailing) {
            if let count {
                Color.clear
                    .frame(width: 0, height: 0)
                    .overlay { UnreadBadge(count: count, icon: icon, ring: ring) }
                    .offset(x: icon * 0.15, y: -icon * 0.12)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .animation(Motion.quick, value: count)
    }
}

extension Tab {
    /// The badge's count for this tab as a pin, nil for none: the page's own
    /// title, not the name the pin was given (Tab.label), and nothing while
    /// it sleeps, when the last count it heard could be long out of date.
    var unread: String? {
        guard !asleep, Unread.presentation(for: pageAddress?.host()) != .hidden else { return nil } // [savannah]
        // [savannah] begin
        return Unread.count(in: title)
    }
        // [savannah] end

    // [savannah] begin
    var unreadBesideTitle: String? {
        Unread.presentation(for: pageAddress?.host()) == .badge ? unread : nil
    // [savannah] end
    }
}
