import SwiftUI

// [savannah] A tab playing sound shows it playing: three little bars that
// rise and fall at the end of its row, in place of a still speaker. Under
// the pointer, and once muted, the speaker comes back, as the button that
// mutes it. Each bar keeps its own time, so they never move as one. With
// Reduce Motion they stand still at three heights. Hooked into Speaker
// (Side.swift).

struct SoundBars: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var colour: Color = Palette.muted

    /// Each bar's own rhythm, in seconds, and where it starts in it.
    static let periods: [Double] = [0.62, 0.81, 0.53]
    static let offsets: [Double] = [0, 0.37, 0.71]
    static let still: [CGFloat] = [0.55, 1, 0.75]

    /// How tall a bar stands, 0.3 to 1 of the row's mark, at `time`.
    static func height(bar: Int, at time: Double) -> CGFloat {
        let period = periods[bar]
        let turn = ((time / period) + offsets[bar]).truncatingRemainder(dividingBy: 1)
        // Up and down, eased, never quite to nothing.
        return 0.3 + 0.7 * CGFloat((1 - cos(turn * 2 * .pi)) / 2)
    }

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            HStack(alignment: .center, spacing: 1.5) {
                ForEach(0..<3, id: \.self) { bar in
                    Capsule()
                        .fill(colour)
                        .frame(width: 2, height: 9 * (reduceMotion ? Self.still[bar] : Self.height(bar: bar, at: time)))
                }
            }
            .frame(width: 15, height: 15)
        }
        .accessibilityHidden(true)
    }
}
