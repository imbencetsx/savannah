import SwiftUI

/// Edit › Type Clipboard's run in the sidebar, just above the space buttons
/// at the column's foot, only while one is under way in this window: how
/// far it has got, Pause or Resume, and an X that ends it. Anything that
/// interrupts typing (a key, a click, the field losing focus) pauses it, and
/// Resume goes on from there (ClipboardTyping).
struct ClipboardTypingRow: View {
    @Environment(\.greys) private var greys
    @ObservedObject var prefs: Preferences
    @ObservedObject private var typing = ClipboardTyping.shared
    @ObservedObject private var progress = ClipboardTyping.shared.progress

    @State private var hovering = false

    /// Whether the run belongs to this window's sidebar.
    @MainActor static func shown(in browser: Browser) -> Bool {
        let typing = ClipboardTyping.shared
        return typing.isTyping && typing.window != nil && typing.window === browser.window
    }

    var body: some View {
        let paused = typing.isPaused
        HStack(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    icon(paused)
                    words(paused, long: true)
                }
                words(paused, long: true)
                words(paused, long: false)
                icon(paused)
            }
            Spacer(minLength: 0)
            // Explicitly Pause or Resume, as drawn: a click on the row pauses
            // a run before the button hears it, so a toggle would undo it.
            if paused {
                control("play.fill", "Resume typing") { typing.resume() }
            } else {
                control("pause.fill", "Pause typing") { typing.pause() }
            }
            control("xmark", "Stop typing") { typing.stop() }
        }
        .padding(.leading, 10)
        .padding(.trailing, 4)
        .frame(height: prefs.sideRow)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .bottomLeading) {
            // How much is typed, as a thin line along the row's foot.
            GeometryReader { box in
                Capsule()
                    .fill(Palette.ink.opacity(paused ? 0.18 : 0.32))
                    .frame(width: max(0, (box.size.width - 20) * progress.fraction), height: 2)
                    .offset(x: 10, y: box.size.height - 4)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .fill(hovering ? greys.hover : .clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 9, style: .continuous)
                .strokeBorder(Palette.hairline, lineWidth: 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .onHover { hovering = $0 }
        .help(paused
              ? "Type Clipboard is paused. Resume goes on where it stopped; the X ends it."
              : "Type Clipboard is typing. Any key or click pauses it.")
        .animation(Motion.quick, value: hovering)
        .animation(Motion.quick, value: paused)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(paused ? "Typing paused" : "Typing")
    }

    private func icon(_ paused: Bool) -> some View {
        Image(systemName: paused ? "keyboard.badge.ellipsis" : "keyboard")
            .font(.system(size: 12))
            .foregroundStyle(Palette.muted)
    }

    private func words(_ paused: Bool, long: Bool) -> some View {
        let percent = Int((progress.fraction * 100).rounded())
        let text = paused
            ? (long ? "Paused · \(percent)%" : "Paused")
            : (long ? "Typing · \(percent)%" : "\(percent)%")
        return Text(text)
            .font(.system(size: 12.5))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .monospacedDigit()
    }

    private func control(_ symbol: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(Palette.ink.opacity(0.75))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(label)
        .accessibilityLabel(label)
    }
}
