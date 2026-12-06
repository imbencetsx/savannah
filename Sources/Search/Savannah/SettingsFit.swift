import AppKit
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

    /// Narrower than this, a row's control goes under its words, which
    /// otherwise broke a letter to a line beside a picker, and the lines
    /// under a row start at its edge rather than past its icon.
    static let compactBelow: CGFloat = 500

    static func compactRows(_ width: CGFloat) -> Bool { width > 0 && width < compactBelow }

    /// Find a setting given the keys again, in the rail or the menu that
    /// took its place: the caret after the words, as it was, not every
    /// word chosen for the next key to replace.
    @MainActor static func caretToEnd(of words: String, tries: Int = 6) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
            let editor = NSApp.windows.lazy.compactMap { $0.firstResponder as? NSTextView }.first { $0.string == words }
            guard let editor else {
                if tries > 0 { caretToEnd(of: words, tries: tries - 1) }
                return
            }
            editor.selectedRange = NSRange(location: (editor.string as NSString).length, length: 0)
        }
    }
}

/// Choices side by side, as many to a line as fit, the rest on the next:
/// one line, top-aligned, wherever they all fit, as an HStack has them.
/// Settings' pictures in a narrow tab, which were cut at its edge.
struct WrapLayout: Layout {
    var spacing: CGFloat
    var lineSpacing: CGFloat = 10

    static func lines(_ widths: [CGFloat], room: CGFloat, spacing: CGFloat) -> [[Int]] {
        var lines: [[Int]] = [], line: [Int] = [], used: CGFloat = 0
        for (i, width) in widths.enumerated() {
            let need = line.isEmpty ? width : used + spacing + width
            if need > room, !line.isEmpty {
                lines.append(line)
                line = [i]
                used = width
            } else {
                line.append(i)
                used = need
            }
        }
        if !line.isEmpty { lines.append(line) }
        return lines
    }

    private func laid(_ subviews: Subviews, room: CGFloat) -> (sizes: [CGSize], lines: [[Int]]) {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        return (sizes, Self.lines(sizes.map(\.width), room: room, spacing: spacing))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (sizes, lines) = laid(subviews, room: proposal.width ?? .infinity)
        var height: CGFloat = 0, widest: CGFloat = 0
        for line in lines {
            height += line.map { sizes[$0].height }.max() ?? 0
            widest = max(widest, line.map { sizes[$0].width }.reduce(0, +) + spacing * CGFloat(line.count - 1))
        }
        height += lineSpacing * CGFloat(max(0, lines.count - 1))
        return CGSize(width: widest, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (sizes, lines) = laid(subviews, room: bounds.width)
        var y = bounds.minY
        for line in lines {
            var x = bounds.minX
            for i in line {
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sizes[i]))
                x += sizes[i].width + spacing
            }
            y += (line.map { sizes[$0].height }.max() ?? 0) + lineSpacing
        }
    }
}

private struct SettingsCompactKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// A Settings tab too narrow for a row's control beside its words.
    var settingsCompact: Bool {
        get { self[SettingsCompactKey.self] }
        set { self[SettingsCompactKey.self] = newValue }
    }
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
