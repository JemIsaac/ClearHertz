import Foundation

/// Works out how stiff a string is from how far its partials run sharp.
public struct StiffnessMeasurement: Sendable {
    public enum State: Equatable, Sendable { case collecting(Int), done(Double), timedOut }

    static let readingsNeeded = 5
    static let timeLimit = 15.0

    public private(set) var state = State.collecting(0)
    private let base: Double
    private let stiffness: Double
    private var readings: [Double] = []

    /// Ignores any stored value for this key, so a bad one cannot block a new measurement.
    public init(key: Int, piano: Piano) {
        var piano = piano
        piano.stiffness[key] = nil
        let curve = TuningCurve(piano)
        base = curve.targets[key]
        stiffness = curve.stiffness(key)
    }

    public mutating func add(_ spectrum: Spectrum, elapsed: TimeInterval) {
        guard case .collecting = state else { return }
        if let value = fit(spectrum) { readings.append(value) }
        if readings.count == Self.readingsNeeded {
            state = .done(readings.sorted()[Self.readingsNeeded / 2])
        } else {
            state = elapsed >= Self.timeLimit ? .timedOut : .collecting(readings.count)
        }
    }

    private func fit(_ spectrum: Spectrum) -> Double? {
        // (f/n)² = base² + base² × stiffness × n², a straight line in n².
        var points: [(x: Double, y: Double)] = []
        var base = base
        var stiffness = stiffness
        for n in 1...10 {
            let expected = base * partialRatio(n, stiffness)
            let range = points.isEmpty ? Tuner.lockedRange : Tuner.searchRange
            guard let peak = spectrum.peak(near: expected, cents: range) else { continue }
            points.append((Double(n * n), pow(peak.frequency / Double(n), 2)))
            if points.count >= 3, let line = Self.line(points), line.slope > 0 {
                base = line.start.squareRoot()
                stiffness = line.slope / line.start
            } else {
                let squares = points.map { $0.y / (1 + stiffness * $0.x) }
                base = (squares.reduce(0, +) / Double(squares.count)).squareRoot()
            }
        }
        guard points.count >= 4, let line = Self.line(points) else { return nil }
        let value = line.slope / line.start
        return Piano.stiffnessRange.contains(value) ? value : nil
    }

    private static func line(_ points: [(x: Double, y: Double)]) -> (slope: Double, start: Double)? {
        let count = Double(points.count)
        let meanX = points.reduce(0) { $0 + $1.x } / count
        let meanY = points.reduce(0) { $0 + $1.y } / count
        let slope = points.reduce(0) { $0 + ($1.x - meanX) * ($1.y - meanY) }
            / points.reduce(0) { $0 + pow($1.x - meanX, 2) }
        let start = meanY - slope * meanX
        return start > 0 ? (slope, start) : nil
    }
}
