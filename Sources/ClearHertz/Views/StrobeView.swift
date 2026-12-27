import SwiftUI

/// Moving bands above a needle. Both go right for sharp and left for flat.
struct StrobeView: View {
    let cents: Double?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var motion = Motion()

    var body: some View {
        TimelineView(.animation(paused: cents == nil || reduceMotion)) { timeline in
            Canvas { context, size in
                let speed = reduceMotion ? 0 : cents ?? 0
                draw(in: context, size, phase: motion.advance(to: timeline.date, cents: speed))
            }
        }
        .background(.quaternary.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityHidden(true)  // the note readout already says all of this
    }

    private func draw(in context: GraphicsContext, _ size: CGSize, phase: Double) {
        let strobeHeight = size.height * 0.5
        if let cents {
            let good = abs(cents) < inTuneCents
            var x = phase - Motion.period
            while x < size.width {
                let band = CGRect(x: x, y: 0, width: Motion.period / 2, height: strobeHeight)
                context.fill(Path(band), with: .color(good ? .green : .accentColor))
                x += Motion.period
            }
            let pinned = min(max(cents, -50), 50)
            let needle = CGRect(x: size.width / 2 + pinned / 50 * (size.width / 2 - 8) - 4, y: strobeHeight + 6,
                                width: 8, height: size.height - strobeHeight - 12)
            context.fill(Path(roundedRect: needle, cornerRadius: 4), with: .color(good ? .green : .orange))
        }
        let centre = CGRect(x: size.width / 2 - 1, y: strobeHeight, width: 2, height: size.height - strobeHeight)
        context.fill(Path(centre), with: .color(.secondary))
    }

    /// Where the bands are. A class, so drawing can move them without redrawing the whole view.
    private final class Motion {
        static let period = 76.0
        /// Points per second for each cent.
        static let speed = 24.0
        private var phase = 0.0
        private var last: Date?

        func advance(to date: Date, cents: Double) -> Double {
            let elapsed = min(max(date.timeIntervalSince(last ?? date), 0), 0.1)
            last = date
            // Beyond 50 cents the bands would seem to run backwards.
            phase += min(max(cents, -50), 50) * Self.speed * elapsed
            phase = phase.truncatingRemainder(dividingBy: Self.period)
            if phase < 0 { phase += Self.period }
            return phase
        }
    }
}
