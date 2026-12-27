import Charts
import SwiftUI
import TuningEngine

/// Three colours checked to stay apart for colour-blind people, in light and dark.
enum Series {
    static let colors = [color(0x257DE0, 0x338CED), color(0xF47230, 0xE76624), color(0x00B894, 0x00A888)]

    private static func color(_ light: Int, _ dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let value = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(value >> 16 & 255) / 255, green: CGFloat(value >> 8 & 255) / 255,
                           blue: CGFloat(value & 255) / 255, alpha: 1)
        })
    }
}

enum Pane: String, CaseIterable {
    case curve = "Curve", intervals = "Intervals", spectrum = "Spectrum", overtones = "Overtones", history = "History"
}

struct GraphsView: View {
    let session: TunerSession
    @State var pane = Pane.curve

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Graph", selection: $pane) {
                ForEach(Pane.allCases, id: \.self) { Text($0.rawValue) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            switch pane {
            case .curve: CurveView(session: session)
            case .intervals: IntervalsView(session: session)
            case .spectrum: SpectrumView(session: session)
            case .overtones: OvertonesView(session: session)
            case .history: HistoryView(session: session)
            }
        }
    }
}

/// How far each interval is from pure across the piano, when every string is on target.
private struct IntervalsView: View {
    enum Family: String, CaseIterable {
        case octaves = "Octaves", fifths = "Fifths and fourths", wide = "Wide intervals"

        var intervals: [TuningInterval] {
            switch self {
            case .octaves: [.octave2, .octave4, .octave6]
            case .fifths: [.fifth3, .fifth6, .fourth4]
            case .wide: [.twelfth3, .doubleOctave4, .nineteenth6]
            }
        }
    }

    let session: TunerSession
    @State private var family = Family.octaves
    @State private var showsBeats = false
    @State private var hovered: Int?

    private struct Point: Identifiable {
        let interval: TuningInterval
        let key: Int
        let value: Double
        var id: String { "\(interval.rawValue)\(key)" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Picker("Show", selection: $family) {
                    ForEach(Family.allCases, id: \.self) { Text($0.rawValue) }
                }
                Picker("In", selection: $showsBeats) {
                    Text("Cents").tag(false)
                    Text("Beats per second").tag(true)
                }
                Spacer()
                Text(readout).font(.callout).monospacedDigit().foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            chart
        }
    }

    private func value(_ interval: TuningInterval, _ key: Int) -> Double? {
        session.curve.error(of: interval, from: key).map { showsBeats ? $0.beats : $0.cents }
    }

    private var readout: String {
        let key = hovered ?? session.key
        let values = family.intervals.compactMap { interval in
            value(interval, key).map { "\(interval.lowPartial):\(interval.highPartial)  \(String(format: "%+.1f", $0))" }
        }
        return "From \(noteName(key)):  " + (values.isEmpty ? "beyond the top key" : values.joined(separator: "    "))
    }

    private var chart: some View {
        let points = family.intervals.flatMap { interval in
            session.piano.keys.compactMap { key in value(interval, key).map { Point(interval: interval, key: key, value: $0) } }
        }
        return Chart {
            RuleMark(y: .value("Pure", 0)).foregroundStyle(Color.secondary).lineStyle(StrokeStyle(lineWidth: 1))
            ForEach(points) { point in
                LineMark(x: .value("Lower key", point.key), y: .value("Error", point.value))
                    .foregroundStyle(by: .value("Interval", point.interval.title))
                    .lineStyle(StrokeStyle(lineWidth: 2))
            }
            if let hovered { RuleMark(x: .value("Key", hovered)).foregroundStyle(Color.secondary.opacity(0.5)) }
        }
        .chartForegroundStyleScale(domain: family.intervals.map(\.title), range: Series.colors)
        .chartXSelection(value: Binding { hovered } set: { hovered = $0.map { min(max($0, session.piano.lowestKey), session.piano.highestKey) } })
        .keyAxis(session.piano.keys)
        .chartYAxisLabel(showsBeats ? "beats per second (above 0 is wide)" : "cents (above 0 is wide)")
    }
}

private struct SpectrumView: View {
    let session: TunerSession

    var body: some View {
        let low = session.target.partial(session.key, 1) * 0.7
        let high = min(low * 16, 20_000)
        let line = session.spectrum?.outline(from: low, to: high, points: 400) ?? []
        VStack(alignment: .leading, spacing: 6) {
            Text("The sound now, around \(noteName(session.key)). The dashed lines are where its overtones belong.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Chart {
                ForEach(1..<9, id: \.self) { n in
                    let frequency = session.target.partial(session.key, n)
                    if frequency < high {
                        RuleMark(x: .value("Overtone", frequency))
                            .foregroundStyle(Color.secondary)
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                            .annotation(position: .top, spacing: 0) { Text("\(n)").font(.caption).foregroundStyle(.secondary) }
                    }
                }
                ForEach(Array(line.enumerated()), id: \.offset) { _, point in
                    LineMark(x: .value("Frequency", point.frequency), y: .value("Level", point.level))
                        .foregroundStyle(Series.colors[0])
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                }
            }
            .chartXScale(domain: low...high, type: .log)
            .chartYScale(domain: -100...0)
            .chartXAxisLabel("hertz")
            .chartYAxisLabel("decibels")
        }
    }
}

private struct OvertonesView: View {
    @Bindable var session: TunerSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(caption).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Picker("Read the pitch from", selection: $session.partial) {
                    Text("Automatic (\(Tuner.shownPartial(session.key)))").tag(Int?.none)
                    ForEach(1..<9, id: \.self) { Text("Overtone \($0)").tag(Int?.some($0)) }
                }
                .fixedSize()
            }
            Chart(Array(levels.enumerated()), id: \.offset) { index, level in
                BarMark(x: .value("Overtone", "\(index + 1)"), yStart: .value("Floor", -100), yEnd: .value("Level", level), width: 22)
                    .foregroundStyle(Series.colors[0])
                    .cornerRadius(4)
                    .annotation(position: .top) {
                        if level > -100 { Text("\(Int(level))").font(.caption).foregroundStyle(.secondary) }
                    }
            }
            .chartYScale(domain: -100...5)
            .chartXAxisLabel("overtone (1 is the note itself)")
            .chartYAxisLabel("decibels")
        }
    }

    private var isLive: Bool { session.reading != nil && session.spectrum != nil }

    private var levels: [Double] {
        if isLive, let spectrum = session.spectrum {
            return Tuner.partialLevels(spectrum, curve: session.target, key: session.key).map { $0 ?? -100 }
        }
        return session.piano.partialLevels[session.key] ?? Array(repeating: -100, count: 10)
    }

    private var caption: String {
        if isLive { return "\(noteName(session.key)) as it sounds now" }
        if session.piano.partialLevels[session.key] != nil { return "\(noteName(session.key)) when it was measured" }
        return "Play \(noteName(session.key)) to see its overtones"
    }
}

private struct HistoryView: View {
    let session: TunerSession
    @State private var notes = ""
    @State private var chosen: UUID?

    private var history: [TuningRecord] { session.piano.history }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(session.canSaveVisit ? "\(session.left.count) keys noted since the last save" : "Notes are recorded here as you tune")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                TextField("Notes (optional)", text: $notes)
                Button("Save This Tuning") {
                    session.saveVisit(notes: notes)
                    notes = ""
                    chosen = history.first?.id
                }
                .disabled(!session.canSaveVisit || session.raise != nil)
            }
            if history.isEmpty {
                ContentUnavailableView("No Tunings Saved", systemImage: "clock",
                                       description: Text("Save one when you finish, to see how the piano drifts between visits."))
            } else {
                HStack(spacing: 12) {
                    List(history, selection: $chosen) { record in
                        VStack(alignment: .leading) {
                            Text(record.date, format: .dateTime.day().month().year()).fontWeight(.medium)
                            Text(summary(record)).font(.caption).foregroundStyle(.secondary)
                        }
                        .contextMenu { Button("Delete", role: .destructive) { delete(record) } }
                    }
                    .frame(width: 220)
                    if let record = history.first(where: { $0.id == chosen }) ?? history.first { detail(record) }
                }
            }
        }
    }

    private func delete(_ record: TuningRecord) {
        session.piano.history.removeAll { $0.id == record.id }
    }

    private func summary(_ record: TuningRecord) -> String {
        let kind = record.isPitchRaise ? "Pitch raise" : "Tuning"
        return average(record.found).map { "\(kind). Found \(describe($0))" } ?? kind
    }

    private func detail(_ record: TuningRecord) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("A4 = \(record.a4.formatted()) Hz, \(record.style), \(record.temperament)").font(.callout)
                Spacer()
                Button("Delete", systemImage: "trash") { delete(record) }.labelStyle(.iconOnly).help("Delete this record")
            }
            if !record.notes.isEmpty { Text(record.notes).font(.callout).foregroundStyle(.secondary) }
            Chart {
                RuleMark(y: .value("Target", 0)).foregroundStyle(Color.secondary).lineStyle(StrokeStyle(lineWidth: 1))
                ForEach(record.found.keys.sorted(), id: \.self) { key in
                    PointMark(x: .value("Key", key), y: .value("Cents", record.found[key] ?? 0))
                        .foregroundStyle(by: .value("When", "Found"))
                        .symbol(by: .value("When", "Found"))
                }
                ForEach(record.left.keys.sorted(), id: \.self) { key in
                    PointMark(x: .value("Key", key), y: .value("Cents", record.left[key] ?? 0))
                        .foregroundStyle(by: .value("When", "Left"))
                        .symbol(by: .value("When", "Left"))
                }
            }
            .chartForegroundStyleScale(domain: ["Found", "Left"], range: Array(Series.colors.prefix(2)))
            .keyAxis(session.piano.keys)
            .chartYAxisLabel("cents from target")
        }
    }
}
