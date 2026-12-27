import Charts
import SwiftUI
import TuningEngine

struct CurveView: View {
    let session: TunerSession

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                let measured = session.piano.keys.filter { session.piano.stiffness[$0] != nil }.count
                Text("\(measured) of \(session.piano.keys.count) keys measured")
                    .foregroundStyle(.secondary)
                Spacer()
                if session.piano.stiffness[session.key] != nil {
                    Button("Forget \(noteName(session.key))'s Measurement") { session.forgetMeasurement(of: session.key) }
                }
            }
            .font(.callout)
            chart
        }
    }

    private var chart: some View {
        Chart(Array(session.piano.keys), id: \.self) { key in
            let measured = session.piano.stiffness[key] != nil
            PointMark(x: .value("Key", key), y: .value("Cents", session.curve.deviation(key)))
                .symbolSize(key == session.key ? 110 : measured ? 55 : 12)
                .foregroundStyle(key == session.key ? Color.orange : .accentColor)
                .accessibilityLabel(noteName(key) + (measured ? ", measured" : ""))
        }
        .keyAxis(session.piano.keys)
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

extension View {
    /// A piano keyboard along the bottom, marked at every A.
    func keyAxis(_ keys: ClosedRange<Int>) -> some View {
        chartXScale(domain: (keys.lowerBound - 1)...(keys.upperBound + 1))
            .chartXAxis {
                AxisMarks(values: keys.filter { $0 % 12 == 0 }) { value in
                    AxisGridLine()
                    AxisValueLabel(anchor: .top) { Text(noteName(value.as(Int.self) ?? 0)) }
                }
            }
    }
}
