import SwiftUI

// [savannah] The Mac's own controls in Settings, wherever Settings is drawn:
// its window, and the tab search://settings opens. Search's drawn ones
// (Switch, Segmented, Pill, Steps, Always, Card) turn into these inside
// Settings from one tagged line each, and stay Search's everywhere else. A
// test run's tab keeps Search's, which its probes press on.

private struct SettingsNativeKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// Inside Settings, drawn with the Mac's own controls.
    var settingsNative: Bool {
        get { self[SettingsNativeKey.self] }
        set { self[SettingsNativeKey.self] = newValue }
    }
}

extension SettingsLook {
    static func native(inWindow: Bool) -> Bool { inWindow || !Store.testing }
    /// The settings window's toolbar, which a section's picture goes under.
    static let toolbar: CGFloat = 52
    /// A group's corners, as System Settings' are.
    static let corner: CGFloat = 14
}

/// A few choices in a line: the Mac's segmented control.
struct NativeSegmented<Option: Hashable>: View {
    let options: [(Option, String)]
    @Binding var selection: Option
    var wide = false
    @Environment(\.switchLabel) private var label

    var body: some View {
        let picker = Picker(label ?? "", selection: $selection) {
            ForEach(options, id: \.0) { option, title in Text(title).tag(option) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        if wide { picker.frame(maxWidth: .infinity) } else { picker.fixedSize() }
    }
}

/// A button as the Mac's settings have them; the one a group is for, in the
/// accent colour.
struct NativePill: View {
    let title: String
    let filled: Bool
    let tint: Color?
    let action: () -> Void

    var body: some View {
        if filled {
            Button(title, action: action).buttonStyle(.borderedProminent)
        } else if let tint {
            Button(action: action) { Text(title).foregroundStyle(tint) }.buttonStyle(.bordered)
        } else {
            Button(title, action: action).buttonStyle(.bordered)
        }
    }
}

/// A value and the Mac's stepper; pressed, the value goes home.
struct NativeSteps: View {
    let text: String
    let homeText: String
    let down: (() -> Void)?
    let up: (() -> Void)?
    let home: () -> Void
    @Environment(\.switchLabel) private var label

    var body: some View {
        HStack(spacing: 6) {
            Button(action: home) { Text(text).monospacedDigit().foregroundStyle(.secondary) }
                .buttonStyle(.plain)
                .help("Back to \(homeText)")
            Stepper(label ?? "", onIncrement: up, onDecrement: down).labelsHidden()
        }
    }
}

/// A group's box: a quiet fill, no line round it.
struct NativeCard: ViewModifier {
    let clips: Bool
    @Environment(\.settingsInWindow) private var inWindow

    func body(content: Content) -> some View {
        let edge = RoundedRectangle(cornerRadius: SettingsLook.corner, style: .continuous)
        let card = content.background(inWindow ? SettingsLook.box : Palette.ground, in: edge)
        if clips { card.clipShape(edge) } else { card }
    }
}

extension SettingsLook {
    /// A breath off the window's own ground, darker in light and lighter in
    /// dark, as the Mac's grouped settings are.
    static let box = Color.primary.opacity(0.045)
}

/// What scrolls under the window's clear toolbar blurs and fades away into
/// it, more the higher, with no line across: the Mac's own edge there is
/// either a band with a line or, with the toolbar clear, nothing at all.
struct SettingsSoftEdge: ViewModifier {
    let on: Bool
    /// How far under the toolbar it reaches.
    private static let below: CGFloat = 22

    func body(content: Content) -> some View {
        content.overlay(alignment: .top) {
            if on {
                Color.clear
                    .frame(height: Self.below)
                    .frame(maxWidth: .infinity)
                    .background { veil.ignoresSafeArea(edges: .top) }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    private var veil: some View {
        let ground = Color(nsColor: .windowBackgroundColor)
        return ZStack {
            Rectangle().fill(.ultraThinMaterial)
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.62), .init(color: .clear, location: 1)],
                                     startPoint: .top, endPoint: .bottom))
            LinearGradient(stops: [.init(color: ground.opacity(0.94), location: 0), .init(color: ground.opacity(0.72), location: 0.5),
                                   .init(color: ground.opacity(0), location: 1)],
                           startPoint: .top, endPoint: .bottom)
        }
    }
}
