import Charts
import SwiftUI
import TuningEngine

struct CurveView: View {
    let session: TunerSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Stretch curve").font(.headline)
                Spacer()
                Text("\(session.piano.stiffness.count) of 88 keys measured")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            chart
        }
    }

    private var chart: some View {
        Chart(0..<88, id: \.self) { key in
            let measured = session.piano.stiffness[key] != nil
            PointMark(x: .value("Key", key), y: .value("Cents", session.curve.deviation(key)))
                .symbolSize(key == session.key ? 110 : measured ? 55 : 12)
                .foregroundStyle(key == session.key ? Color.orange : .accentColor)
                .accessibilityLabel(noteName(key) + (measured ? ", measured" : ""))
        }
        .chartXScale(domain: -1...88)
        .chartXAxis {
            AxisMarks(values: Array(stride(from: 0, to: 88, by: 12))) { value in
                AxisGridLine()
                AxisValueLabel(anchor: .top) { Text(noteName(value.as(Int.self) ?? 0)) }
            }
        }
        .chartYAxisLabel("cents")
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .gesture(SpatialTapGesture().onEnded { tap in
                        guard let plot = proxy.plotFrame else { return }
                        let x = tap.location.x - geometry[plot].origin.x
                        guard let key = proxy.value(atX: x, as: Double.self) else { return }
                        session.select(Int(key.rounded()))
                    })
            }
        }
        .help("Click a key to choose it")
    }
}
