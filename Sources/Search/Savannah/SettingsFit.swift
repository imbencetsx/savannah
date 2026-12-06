import SwiftUI

/// What savannah adds to Settings for small windows and for VoiceOver:
/// the sections in a menu when the tab is too narrow for its rail (a wide
/// sidebar in a small window), and every switch named after its row.
enum SettingsFit {
    /// The rail's width, its hairline and the least a section needs beside
    /// it. Narrower than this, the sections go in a menu above the section.
    static let leastTabbed: CGFloat = 196 + 1 + 360

    /// Whether a Settings tab this wide keeps its rail beside the section.
    static func railFits(_ width: CGFloat) -> Bool { width <= 0 || width >= leastTabbed }

    /// Without the rail, the sections' menu and Find a setting share a
    /// line from this wide; narrower, the field goes under the menu.
    static let menuAndFind: CGFloat = 360

    static func menuBesideFind(_ width: CGFloat) -> Bool { width >= menuAndFind }
}

/// One line of a split's pages in the column (Settings › Tabs › Splits in
/// one line): what each page's title gets of the column's width.
enum SplitLine {
    /// A page's own parts, end to end: its air at the left, the mark, the
    /// gap after it, the gap before the cross, the cross, its air at the right.
    static func fixed(mark: CGFloat) -> CGFloat { 10 + mark + 8 + 8 + 15 + 7 }

    /// The title's room in one of `count` even shares of `width`, less
    /// the hairlines between them.
    static func titleRoom(_ width: CGFloat, count: Int, mark: CGFloat) -> CGFloat {
        let count = CGFloat(max(1, count))
        return (width - (count - 1)) / count - fixed(mark: mark)
    }
}

private struct SwitchLabelKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// The name a Settings switch says to VoiceOver: its row's title.
    var switchLabel: String? {
        get { self[SwitchLabelKey.self] }
        set { self[SwitchLabelKey.self] = newValue }
    }
}

extension View {
    /// The name, when there is one; the view as it is otherwise.
    @ViewBuilder func switchNamed(_ label: String?) -> some View {
        if let label { accessibilityLabel(label) } else { self }
    }
}
