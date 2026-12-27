import Foundation

/// Turns a piano's settings and measurements into 88 target frequencies.
public struct TuningCurve: Equatable, Sendable {
    /// Ideal base frequency of each key. What you hear is `partial(key, 1)`, very slightly higher.
    public let targets: [Double]
    private let stiffnesses: [Double]
    private let a4: Double

    public init(_ piano: Piano) {
        a4 = piano.a4
        stiffnesses = Self.fillIn(piano.stiffness)
        targets = Self.stretch(piano, stiffnesses)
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

    /// Rough values for a typical piano, used until strings are measured.
    static func defaultStiffness(_ key: Int) -> Double {
        key < 20 ? 3e-4 * pow(0.97, Double(key)) : 1.5e-4 * pow(2, Double(key - 20) / 11)
    }

    /// Between measured keys, interpolates how far they are from the default.
    private static func fillIn(_ measured: [Int: Double]) -> [Double] {
        let keys = measured.keys.sorted()
        guard let first = keys.first, let last = keys.last else { return (0..<88).map(defaultStiffness) }
        func offset(_ key: Int) -> Double { log(measured[key]! / defaultStiffness(key)) }
        return (0..<88).map { key in
            let low = keys.last { $0 <= key } ?? first
            let high = keys.first { $0 >= key } ?? last
            var value = offset(low)
            if high != low { value += (offset(high) - offset(low)) * Double(key - low) / Double(high - low) }
            return defaultStiffness(key) * exp(value)
        }
    }

    private static func stretch(_ piano: Piano, _ stiffness: [Double]) -> [Double] {
        /// Base frequency ratio that makes partial `a` of the low key meet partial `b` of the high key.
        func match(_ low: Int, _ high: Int, _ a: Int, _ b: Int) -> Double {
            partialRatio(a, stiffness[low]) / partialRatio(b, stiffness[high])
        }
        func octave(_ low: Int) -> Double {
            let fourTwo = match(low, low + 12, 4, 2)
            return piano.style == .cleanOctaves ? fourTwo : (fourTwo * match(low, low + 12, 2, 1)).squareRoot()
        }
        func interval(_ key: Int) -> Int {
            piano.style == .pureTwelfths && (key < 36 || key >= 55) ? 19 : 12
        }
        func ratio(_ low: Int, _ high: Int) -> Double {
            if high - low == 19 { return match(low, high, 3, 1) }
            return low < 27 ? match(low, high, 6, 3) : octave(low)
        }

        var base = [Double](repeating: 0, count: 88)
        // The first partial is what sounds, so that is what must land on A4.
        let a4 = piano.a4 / partialRatio(1, stiffness[48])
        for key in 36...48 { base[key] = a4 * pow(octave(36), Double(key - 48) / 12) }
        for key in 49..<88 { base[key] = base[key - interval(key)] * ratio(key - interval(key), key) }
        for key in (0..<36).reversed() { base[key] = base[key + interval(key)] / ratio(key, key + interval(key)) }
        return base.enumerated().map { $1 * pow(2, piano.temperament.offset(key: $0) / 1200) }
    }
}

/// How many times the ideal base frequency partial `n` sounds at. Stiff strings run sharp.
func partialRatio(_ n: Int, _ stiffness: Double) -> Double {
    Double(n) * (1 + stiffness * Double(n * n)).squareRoot()
}
