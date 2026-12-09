import SwiftUI

// [savannah] Tab groups in the column, polished. A group belongs among the
// tabs, not up with the pins: it lies under the dashed line and the New Tab
// row, over the loose tabs, and Clear still keeps it. Kept apart from the
// tabs around it by a soft card of its own, a quiet rail down its rows in its
// colour, a dot by its name, how many tabs it holds, and, folded, a stack
// of its tabs' icons where its rows were. Hooked into Side.swift's column
// plan and groupBlock, and GroupHeading in TabGroups.swift.

enum GroupsAmongTabs {
    static let key = "groups.amongTabs"
    /// Whether groups lie among the tabs. On unless turned off; off, they
    /// stand above the line with the pins, as Search has them.
    static var on: Bool {
        get { Store.settings.object(forKey: key) as? Bool ?? true }
        set { Store.settings.set(newValue, forKey: key) }
    }

    /// Whether the column's groups lie above the line, as Search lays them.
    static func aboveLine(usesGroups: Bool) -> Bool { usesGroups && !on }
    /// Whether they lie under it, among the tabs.
    static func amongTabs(usesGroups: Bool) -> Bool { usesGroups && on }
}

/// The group's colour, as its pieces wear it: its own, or the column's ink
/// without one.
enum GroupInk {
    static func colour(_ index: Int?) -> Color? {
        guard let index, index > 0, Spaces.colours.indices.contains(index) else { return nil }
        return Spaces.colours[index]
    }
}

/// The dot by a group's name: filled in its colour, a ring without one.
struct GroupDot: View {
    let colour: Int?

    var body: some View {
        Group {
            if let ink = GroupInk.colour(colour) {
                Circle().fill(ink)
                    .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 0.5))
            } else {
                Circle().strokeBorder(Palette.muted, lineWidth: 1.2)
            }
        }
        .frame(width: 7, height: 7)
        .accessibilityHidden(true)
    }
}

/// How many tabs a group holds, small and quiet beside its name.
struct GroupCount: View {
    @Environment(\.greys) private var greys
    let count: Int

    var body: some View {
        Text("\(count)")
            .font(.system(size: 10, weight: .semibold).monospacedDigit())
            .foregroundStyle(Palette.muted)
            .padding(.horizontal, 5)
            .frame(minWidth: 16, minHeight: 15)
            .background(Capsule().fill(greys.tile))
            .accessibilityLabel(count == 1 ? "1 tab" : "\(count) tabs")
    }
}

/// A folded group's tabs, as a little stack of their icons: the first few,
/// each tucked under the one before.
struct GroupFaces: View {
    let tabs: [Tab]
    static let shown = 4
    static let size: CGFloat = 14

    var body: some View {
        HStack(spacing: -4) {
            ForEach(Array(tabs.prefix(Self.shown).enumerated()), id: \.element.id) { index, tab in
                Face(tab: tab)
                    .zIndex(Double(Self.shown - index))
            }
        }
        .accessibilityHidden(true)
    }

    private struct Face: View {
        @ObservedObject var tab: Tab
        @Environment(\.colorScheme) private var scheme

        var body: some View {
            Mark(icon: tab.icon, letter: tab.monogram, size: GroupFaces.size)
                .padding(1.5)
                .background(Circle().fill(scheme == .dark ? Color(white: 0.16) : .white))
                .clipShape(Circle())
        }
    }
}

/// What sets an open group apart in the column: a soft card under its
/// heading and rows, and a rail down its rows in its colour. No edge: a
/// line across the column is the dividers' alone (SideDividerTests).
struct GroupCard: View {
    @Environment(\.colorScheme) private var scheme
    let colour: Int?
    /// Whether it has rows showing under its heading.
    let open: Bool
    let heading: CGFloat
    let corner: CGFloat

    var body: some View {
        let ink = GroupInk.colour(colour)
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack(alignment: .topLeading) {
            // A pane of real Liquid Glass, its colour in the glass; before
            // macOS 26, Search's wash for a coloured group (groupWash) and
            // the faintest card for a plain one.
            Color.clear
                .realGlass(in: shape, tint: ink.map { $0.opacity(scheme == .dark ? 0.22 : 0.16) },
                           otherwise: ink == nil ? (scheme == .dark ? Color.white.opacity(0.05) : Color.black.opacity(0.04)) : .clear)
            if open {
                Capsule()
                    .fill((ink ?? Palette.muted).opacity(ink == nil ? 0.45 : 0.9))
                    .frame(width: 2)
                    .padding(.top, heading + 4)
                    .padding(.bottom, 8)
                    .padding(.leading, 6)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// New Tab in Group, from the group's heading under the pointer: the menu's
/// first item, a click away.
struct GroupPlus: View {
    let act: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: act) {
            Image(systemName: "plus")
                .font(.system(size: 9.5, weight: .semibold))
                .frame(width: 18, height: 18)
                .background(Palette.ink.opacity(hovering ? 0.1 : 0), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("New Tab in Group")
        .accessibilityLabel("New Tab in Group")
        .transition(.opacity)
    }
}

extension GroupCard {
    /// Whether the card is real glass, and so takes the group's colour in
    /// itself: Search's flat wash is then left undrawn (Side.groupWash).
    static var glass: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }
}
