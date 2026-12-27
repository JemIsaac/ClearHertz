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
    /// Strength of partials 1 to 10 in the last good reading, in dB below the loudest.
    public private(set) var levels: [Double] = []
    /// Where the string sounded in the last good reading: its first partial, in hertz.
    public private(set) var pitch = 0.0
    public let key: Int

    /// `cents` is roughly how far off the string is expected to be.
    /// Ignores any stored value for this key, so a bad one cannot block a new measurement.
    public init(key: Int, piano: Piano, cents: Double = 0) {
        self.key = key
        var piano = piano
        piano.stiffness[key] = nil
        let curve = TuningCurve(piano)
        base = curve.targets[key] * pow(2, cents / 1200)
        stiffness = curve.stiffness(key)
    }

    public mutating func add(_ spectrum: Spectrum, elapsed: TimeInterval) {
        guard case .collecting = state else { return }
        if let (value, levels, pitch) = fit(spectrum) {
            readings.append(value)
            self.levels = levels
            self.pitch = pitch
        }
        if readings.count == Self.readingsNeeded {
            state = .done(readings.sorted()[Self.readingsNeeded / 2])
        } else {
            state = elapsed >= Self.timeLimit ? .timedOut : .collecting(readings.count)
        }
    }

    private func fit(_ spectrum: Spectrum) -> (Double, [Double], Double)? {
        // (f/n)² = base² + base² × stiffness × n², a straight line in n².
        var points: [(x: Double, y: Double)] = []
        var levels = [Double](repeating: -100, count: 10)
        var base = base
        var stiffness = stiffness
        for n in 1...10 {
            let expected = base * partialRatio(n, stiffness)
            let range = points.isEmpty ? Tuner.lockedRange : Tuner.searchRange
            guard let peak = spectrum.peak(near: expected, cents: range) else { continue }
            levels[n - 1] = peak.level
            points.append((Double(n * n), pow(peak.frequency / Double(n), 2)))
            if points.count >= 3, let line = Self.line(points), line.slope > 0 {
                base = line.start.squareRoot()
                stiffness = line.slope / line.start
            } else {
                let squares = points.map { $0.y / (1 + stiffness * $0.x) }
                base = (squares.reduce(0, +) / Double(squares.count)).squareRoot()
            }
        }
        // Only even partials means the key an octave higher was played.
        guard levels.indices.contains(where: { $0 % 2 == 0 && levels[$0] > -100 }) else { return nil }
        guard points.count >= 4, let line = Self.line(points) else { return nil }
        let value = line.slope / line.start
        let loudest = levels.max()!
        guard Piano.stiffnessRange.contains(value) else { return nil }
        return (value, levels.map { $0 - loudest }, line.start.squareRoot() * partialRatio(1, value))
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
