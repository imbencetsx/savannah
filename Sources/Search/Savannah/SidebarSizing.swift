import SwiftUI

enum SidebarMeasure: String, CaseIterable, Identifiable {
    case width, inset, topBar, lightsLeft, lightsTop, navigationButton, navigationIcon, addressHeight, addressText, addressButton
    case tabHeight, tabText, tabIcon, pinnedTabIcon, tabSpacing, pinHeight, pinIcon, pinSpacing

    static let settingsKey = "sidebar.sizes"
    /// The switch that makes the sizes count (experimental).
    static let onKey = "sidebar.sizing.on"
    static let idPrefix = "sidebar.size."
    var id: String { Self.idPrefix + rawValue }

    init?(settingsID: String) {
        guard settingsID.hasPrefix(Self.idPrefix) else { return nil }
        self.init(rawValue: String(settingsID.dropFirst(Self.idPrefix.count)))
    }
    var key: String { self == .width ? "sidebar.width" : Self.settingsKey }

    var title: String {
        switch self {
        case .width: return "Sidebar width"
        case .inset: return "Side margins"
        case .topBar: return "Top bar height"
        case .lightsLeft: return "Traffic lights from the left"
        case .lightsTop: return "Traffic lights from the top"
        case .navigationButton: return "Navigation button width"
        case .navigationIcon: return "Navigation icon size"
        case .addressHeight: return "Address bar height"
        case .addressText: return "Address text size"
        case .addressButton: return "Address button width"
        case .tabHeight: return "Tab row height"
        case .tabText: return "Tab title size"
        case .tabIcon: return "Tab icon size"
        case .pinnedTabIcon: return "Pinned tab icon size"
        case .tabSpacing: return "Space between tabs"
        case .pinHeight: return "Pinned tile height"
        case .pinIcon: return "Essentials icon size"
        case .pinSpacing: return "Space between pinned tiles"
        }
    }

    var range: ClosedRange<CGFloat> {
        switch self {
        case .width: return Metrics.sideMin...Metrics.sideMax
        case .inset: return 4...24
        case .topBar: return 32...72
        // The close button's centre, from the column's top-left corner.
        case .lightsLeft: return 8...60
        case .lightsTop: return 8...40
        case .navigationButton: return 18...36
        case .navigationIcon: return 8...24
        case .addressHeight, .tabHeight: return 24...64
        case .addressText, .tabText: return 10...20
        case .addressButton: return 16...36
        case .tabIcon, .pinnedTabIcon: return 12...22
        case .pinIcon: return 8...36
        case .tabSpacing, .pinSpacing: return 0...16
        case .pinHeight: return 24...72
        }
    }

    static func read(_ store: UserDefaults) -> [String: Double] {
        let stored = store.dictionary(forKey: settingsKey) ?? [:]
        return allCases.reduce(into: [:]) { sizes, measure in
            guard measure != .width, let value = stored[measure.rawValue] as? Double,
                  measure.range.contains(CGFloat(value)) else { return }
            sizes[measure.rawValue] = value
        }
    }
}

// [savannah] Settings › Sidebar sizing, experimental: the column's own sizes
// count only while it is on. Off, the column is drawn at its defaults, and
// the sizes chosen are kept for when it is on again. The switch and the
// sizes are stored in Preferences (Prefs.swift); Search's sideRow,
// sideTitle and pinSquare ask here.
extension Preferences {
    /// The column's side margins.
    var sideInset: CGFloat { iconColumn ? 10 : sidebarSize(.inset) }
    /// The space between two of the column's rows.
    var sideRowGap: CGFloat { iconColumn ? 2 : sidebarSize(.tabSpacing) }

    func sideMark(pinned: Bool) -> CGFloat {
        if iconColumn { return defaultSidebarSize(.tabIcon) }
        return sidebarSize(pinned ? .pinnedTabIcon : .tabIcon)
    }

    func pinMark(in tileSize: CGFloat) -> CGFloat {
        // Chosen, or the clean look's own (CleanLook.sizes).
        if let custom = chosenSizes[SidebarMeasure.pinIcon.rawValue].map({ CGFloat($0) })
            ?? (cleanLook && sidebar && !iconColumn ? CleanLook.size(.pinIcon) : nil) {
            return min(custom, tileSize)
        }
        return tileSize * 16 / 34
    }

    /// The sizes chosen, while Sidebar sizing is on; none while it is off.
    var chosenSizes: [String: Double] { sidebarSizing ? sidebarSizes : [:] }

    func sidebarSize(_ measure: SidebarMeasure) -> CGFloat {
        // The width is the column's own, dragged at its edge: it counts
        // whether Sidebar sizing is on or not.
        if measure == .width { return max(sideWidth, sidebarRange(measure).lowerBound) }
        let size = chosenSizes[measure.rawValue].map { CGFloat($0) } ?? defaultSidebarSize(measure)
        // The lights stay inside the top bar: under it, in a narrow column,
        // they lay over back, forward and reload gone down to their row.
        if measure == .lightsTop { return min(size, sidebarRange(.lightsTop).upperBound) }
        return size
    }

    func sidebarRange(_ measure: SidebarMeasure) -> ClosedRange<CGFloat> {
        if measure == .lightsTop {
            // A light is 14 across: its centre at least 8 from the bar's foot.
            let range = measure.range
            return range.lowerBound...max(range.lowerBound, min(range.upperBound, sidebarSize(.topBar) - Self.lightsFoot))
        }
        return measure.range
    }

    /// How far the lights' centre stays above the top bar's foot.
    static let lightsFoot: CGFloat = 8

    func setSidebarSize(_ value: CGFloat, for measure: SidebarMeasure) {
        guard value.isFinite else { return }
        let range = sidebarRange(measure)
        let value = min(range.upperBound, max(range.lowerBound, value))
        if measure == .width {
            sideWidth = value
            narrowed = false
        } else {
            sidebarSizes[measure.rawValue] = Double(value)
        }
    }

    func resetSidebarSizes() {
        sidebarSizes = [:]
        sideWidth = Metrics.side
        narrowed = false
    }

    func defaultSidebarSize(_ measure: SidebarMeasure) -> CGFloat {
        // The clean look's sizes (CleanLook.swift), then Arc mode's roomier
        // rows and taller tiles (ArcMode.swift).
        if cleanLook, let size = CleanLook.size(measure) { return size }
        if arcMode, let size = ArcMode.size(measure, roomy: roomyTabs, squares: roomySquares) { return size }
        switch measure {
        case .width: return Metrics.side
        case .inset: return 10
        case .tabSpacing: return 2
        case .pinSpacing: return 4
        case .topBar: return Metrics.fullStrip
        // Where they always were: 16 in, down the top bar's middle (Lights.centre).
        case .lightsLeft: return Lights.homeX
        case .lightsTop: return Metrics.strip / 2
        case .navigationButton: return 26
        case .navigationIcon: return 11
        case .addressHeight, .tabHeight: return roomyTabs ? 36 : 28
        case .addressText: return 13
        case .addressButton: return 22
        case .tabText: return roomyTabs ? 14 : 12.5
        case .tabIcon, .pinnedTabIcon: return roomyTabs ? 17 : 15
        case .pinIcon: return pinSquare * 16 / 34
        case .pinHeight: return SideBar.square(roomy: roomyTabs, squares: roomySquares)
        }
    }
}

// MARK: - back, forward and reload in the lights' row

// [savannah] Back, forward and reload at the size Sidebar sizing gives them,
// shrinking to fit beside the lights wherever the lights have moved
// (Lights.shift). SideBar's helmBelow and rowHelmDoors call in here.
extension SideBar {
    /// Between back, forward and reload in the lights' row: with Clean look
    /// none, the three one group at the row's far end, and the room they
    /// leave between them and the sidebar's button beside the lights.
    @MainActor static func helmGap(_ prefs: Preferences) -> CGFloat { CleanLook.on(prefs) ? 0 : 4 }

    /// Whether back, forward and reload go down to a row of their own: the
    /// column too narrow for them, at their size, beside the lights.
    @MainActor static func savannahHelmBelow(_ width: CGFloat, lightsAway: Bool, prefs: Preferences) -> Bool {
        let count = CGFloat(prefs.rowHelmDoors)
        guard !lightsAway, count > 0 else { return false }
        let doors = count * prefs.sidebarSize(.navigationButton) + (count - 1) * helmGap(prefs)
        return width - 20 - doors < lightsBeside + Lights.shift
    }

    /// The doors as the lights' row has them, at the least they shrink to:
    /// none when they have gone down under it.
    @MainActor static func savannahRowHelmDoors(_ width: CGFloat, lightsAway: Bool, prefs: Preferences) -> CGFloat {
        let count = CGFloat(prefs.rowHelmDoors)
        guard count > 0, !helmBelow(width, lightsAway: lightsAway, prefs: prefs) else { return 0 }
        return count * 18 + (count - 1) * helmGap(prefs)
    }

    /// The sidebar's button beside the lights (FoldDoor): as wide as back,
    /// forward and reload are set.
    @MainActor static var foldWidth: CGFloat { Shared.prefs.sidebarSize(.navigationButton) }

    /// Space for the doors shown in the lights' row: none when they have
    /// gone down to their own row.
    @MainActor static func helmWidth(_ width: CGFloat, lightsAway: Bool, fold: Bool, prefs: Preferences) -> CGFloat {
        let count = CGFloat(prefs.rowHelmDoors)
        guard count > 0, !helmBelow(width, lightsAway: lightsAway, prefs: prefs) else { return 0 }
        return count * navigationButton(width, lightsAway: lightsAway, fold: fold, prefs: prefs) + (count - 1) * helmGap(prefs)
    }

    /// One of back, forward and reload: the size Sidebar sizing gives it,
    /// smaller where the row has less room beside the lights.
    @MainActor static func navigationButton(_ width: CGFloat, lightsAway: Bool, fold: Bool, prefs: Preferences) -> CGFloat {
        let count = CGFloat(prefs.rowHelmDoors)
        guard count > 0 else { return prefs.sidebarSize(.navigationButton) }
        // On a row of their own under the lights: as wide as set, but never
        // past that row's width either.
        if helmBelow(width, lightsAway: lightsAway, prefs: prefs) {
            return max(14, min(prefs.sidebarSize(.navigationButton), floor((width - 20 - (count - 1) * 4) / count)))
        }
        let lightsRoom = lightsAway ? 0 : Metrics.sideLightsLeast + Lights.shift
        let room = width - 20 - lightsRoom - foldDoor(fold) - (count - 1) * helmGap(prefs)
        return max(14, min(prefs.sidebarSize(.navigationButton), floor(room / count)))
    }
}

// MARK: - the New tab row, for the bench

private struct SidePreviewCopyKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Drawn as a copy in the space's preview, not the column's own row.
    var sidePreviewCopy: Bool {
        get { self[SidePreviewCopyKey.self] }
        set { self[SidePreviewCopyKey.self] = newValue }
    }
}

/// Where the column's New tab row is drawn, for the bench (`columnscroll`),
/// test runs only: measured by the row itself, never by the preview's copy
/// of it, which wrote over it and cleared it as it went.
struct NewTabRowMeasure: ViewModifier {
    @Environment(\.sidePreviewCopy) private var copy

    func body(content: Content) -> some View {
        content.background {
            if Store.testing, !copy {
                Color.clear
                    .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .global) }) { SideBar.newTabRow = $0 }
                    .onDisappear { SideBar.newTabRow = nil }
            }
        }
    }
}
