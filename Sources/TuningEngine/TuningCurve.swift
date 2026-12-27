import Foundation

/// Turns a piano's settings and measurements into 88 target frequencies.
public struct TuningCurve: Equatable, Sendable {
    /// Ideal base frequency of each key. What you hear is `partial(key, 1)`, very slightly higher.
    public let targets: [Double]
    /// The keys this piano has. Targets are worked out for all 88, but only these are ever used.
    public let keys: ClosedRange<Int>
    private let stiffnesses: [Double]
    private let a4: Double

    public init(_ piano: Piano) {
        a4 = piano.a4
        keys = piano.keys
        stiffnesses = Self.fillIn(piano.stiffness.filter { piano.keys.contains($0.key) })
        let cents = Self.solve(piano, stiffnesses)
        let (a4, stiffnesses) = (a4, stiffnesses)
        targets = (0..<88).map { key in
            let bass = max(0, Double(36 - key) / 36)
            let treble = max(0, Double(key - 60) / 27)
            let extra = piano.trebleStretch * treble * treble - piano.bassStretch * bass * bass
            let total = Double(100 * (key - 48)) + cents[key] + extra
                + piano.temperament.offset(key: key, root: piano.temperamentRoot)
            // The first partial is what sounds, so that is what must land on the target.
            return a4 * pow(2, total / 1200) / partialRatio(1, stiffnesses[key])
        }
    }

    private init(targets: [Double], keys: ClosedRange<Int>, stiffnesses: [Double], a4: Double) {
        self.targets = targets
        self.keys = keys
        self.stiffnesses = stiffnesses
        self.a4 = a4
    }

    /// The same curve with each key moved by some cents.
    public func shifted(by cents: [Double]) -> TuningCurve {
        TuningCurve(targets: zip(targets, cents).map { $0 * pow(2, $1 / 1200) }, keys: keys, stiffnesses: stiffnesses, a4: a4)
    }

    public func stiffness(_ key: Int) -> Double { stiffnesses[key] }

    /// Frequency of the nth partial of a key.
    public func partial(_ key: Int, _ n: Int) -> Double {
        targets[key] * partialRatio(n, stiffnesses[key])
    }

    /// Cents between the key's first partial and equal temperament.
    public func deviation(_ key: Int) -> Double {
        1200 * log2(partial(key, 1) / (a4 * pow(2, Double(key - 48) / 12)))
    }

    /// How far an interval is from pure when both keys are on target, or nil if its upper key is off the piano.
    /// Positive is wide.
    public func error(of interval: TuningInterval, from low: Int) -> (cents: Double, beats: Double)? {
        let high = low + interval.semitones
        guard keys.contains(low), keys.contains(high) else { return nil }
        let below = partial(low, interval.lowPartial)
        let above = partial(high, interval.highPartial)
        return (1200 * log2(above / below), above - below)
    }

    /// Rough values for a typical piano, used until strings are measured.
    static func defaultStiffness(_ key: Int) -> Double {
        key < 20 ? 3e-4 * pow(0.97, Double(key)) : 1.5e-4 * pow(2, Double(key - 20) / 11)
    }

    /// Between measured keys, interpolates how far they are from the default.
    private static func fillIn(_ measured: [Int: Double]) -> [Double] {
        let offsets = measured.reduce(into: [:]) { $0[$1.key] = log($1.value / defaultStiffness($1.key)) }
        guard let filled = interpolate(offsets) else { return (0..<88).map(defaultStiffness) }
        return (0..<88).map { defaultStiffness($0) * exp(filled[$0]) }
    }

    // MARK: Optimisation

    /// How strongly the curve resists bending. High enough to smooth out measuring errors.
    private static let smoothness = 300.0

    /// Finds the stretch in cents, for each key, that brings the style's intervals closest to pure.
    /// It minimises the weighted sum of squared interval errors, with A4 fixed at 0.
    private static func solve(_ piano: Piano, _ stiffness: [Double]) -> [Double] {
        var matrix = [[Double]](repeating: [Double](repeating: 0, count: 88), count: 88)
        var right = [Double](repeating: 0, count: 88)
        let loudness = loudnessTable(piano.partialLevels)

        for (interval, weight) in piano.style.weights where weight > 0 {
            for low in piano.keys where piano.keys.contains(low + interval.semitones) {
                let high = low + interval.semitones
                let above = partialCents(interval.highPartial, stiffness[high])
                let below = partialCents(interval.lowPartial, stiffness[low])
                let error = Double(100 * interval.semitones) + above - below
                let frequency = Double(interval.lowPartial) * 440 * pow(2, Double(low - 48) / 12)
                let heard = loudness[low][interval.lowPartial - 1] * loudness[high][interval.highPartial - 1]
                let w = weight * audibility(frequency) * heard
                matrix[high][high] += w
                matrix[low][low] += w
                matrix[high][low] -= w
                matrix[low][high] -= w
                right[high] -= w * error
                right[low] += w * error
            }
        }
        let bend = [1.0, -2, 1]
        for middle in 1..<87 {
            for i in 0..<3 {
                for j in 0..<3 { matrix[middle - 1 + i][middle - 1 + j] += smoothness * bend[i] * bend[j] }
            }
        }
        for key in 0..<88 {
            matrix[48][key] = 0
            matrix[key][48] = 0
        }
        matrix[48][48] = 1
        right[48] = 0
        return solveSymmetric(matrix, right)
    }

    /// Cents of a partial above the first one.
    private static func partialCents(_ n: Int, _ stiffness: Double) -> Double {
        1200 * log2(partialRatio(n, stiffness) / partialRatio(1, stiffness))
    }

    /// Beats are heard best around 900 Hz. This is what picks 6:3 octaves in the bass and 2:1 in the treble.
    private static func audibility(_ frequency: Double) -> Double {
        exp(-pow(log2(frequency / 900) / 1.6, 2)) + 0.02
    }

    /// Measured partial strengths as 0.1 to 1. Keys between measured ones use the nearest.
    private static func loudnessTable(_ levels: [Int: [Double]]) -> [[Double]] {
        let keys = levels.keys.sorted()
        return (0..<88).map { key in
            guard let nearest = keys.min(by: { abs($0 - key) < abs($1 - key) }), let measured = levels[nearest] else {
                return [Double](repeating: 1, count: 10)
            }
            return (0..<10).map { $0 < measured.count ? max(0.1, pow(10, measured[$0] / 40)) : 0.1 }
        }
    }

    /// Cholesky decomposition, for a symmetric positive definite matrix.
    private static func solveSymmetric(_ matrix: [[Double]], _ right: [Double]) -> [Double] {
        let size = right.count
        var lower = [[Double]](repeating: [Double](repeating: 0, count: size), count: size)
        for i in 0..<size {
            for j in 0...i {
                var sum = matrix[i][j]
                for k in 0..<j { sum -= lower[i][k] * lower[j][k] }
                lower[i][j] = i == j ? max(sum, 1e-12).squareRoot() : sum / lower[j][j]
            }
        }
        var answer = right
        for i in 0..<size {
            for k in 0..<i { answer[i] -= lower[i][k] * answer[k] }
            answer[i] /= lower[i][i]
        }
        for i in (0..<size).reversed() {
            for k in (i + 1)..<max(size, i + 1) { answer[i] -= lower[k][i] * answer[k] }
            answer[i] /= lower[i][i]
        }
        return answer
    }
}

/// How many times the ideal base frequency partial `n` sounds at. Stiff strings run sharp.
func partialRatio(_ n: Int, _ stiffness: Double) -> Double {
    Double(n) * (1 + stiffness * Double(n * n)).squareRoot()
}

/// Straight lines between known keys, level beyond them. Nil if nothing is known.
func interpolate(_ known: [Int: Double]) -> [Double]? {
    let keys = known.keys.sorted()
    guard let first = keys.first, let last = keys.last else { return nil }
    return (0..<88).map { key in
        let low = keys.last { $0 <= key } ?? first
        let high = keys.first { $0 >= key } ?? last
        guard high > low else { return known[low]! }
        let share = Double(key - low) / Double(high - low)
        return known[low]! + (known[high]! - known[low]!) * share
    }
}
