import Foundation

public struct Reading: Equatable, Sendable {
    public let key: Int
    /// Positive is sharp.
    public let cents: Double
    /// The partial it was read from.
    public let partial: Int

    public init(key: Int, cents: Double, partial: Int = 1) {
        self.key = key
        self.cents = cents
        self.partial = partial
    }
}

public enum Tuner {
    static let searchRange = 43.0
    static let lockedRange = 100.0

    /// The partial that is loudest and clearest in each part of the piano.
    public static func shownPartial(_ key: Int) -> Int {
        key < 24 ? 6 : key < 40 ? 4 : key < 60 ? 2 : 1
    }

    /// Nil when no note is heard.
    ///
    /// For a piano far from pitch, `shift` says how many cents off each key is expected to be. The answer is still
    /// measured from the curve itself. `partial` overrides which partial is read.
    public static func read(_ spectrum: Spectrum, curve: TuningCurve, lockedKey: Int?,
                            shift: [Double]? = nil, partial: Int? = nil) -> Reading? {
        let expected = shift.map(curve.shifted) ?? curve
        guard let key = lockedKey ?? detect(spectrum, expected) else { return nil }
        let offset = shift?[key] ?? 0
        // A locked string may be anywhere on its way from where it was found to where it belongs.
        let isLocked = lockedKey != nil
        let centre = pow(2, (isLocked ? offset / 2 : offset) / 1200)
        let range = isLocked ? lockedRange + abs(offset) / 2 : searchRange

        func reading(_ n: Int) -> (reading: Reading, level: Double)? {
            guard let peak = spectrum.peak(near: curve.partial(key, n) * centre, cents: range) else { return nil }
            let cents = 1200 * log2(peak.frequency / curve.partial(key, n))
            return (Reading(key: key, cents: cents, partial: n), peak.level)
        }
        // High partials are close together, so over a long way one could be taken for the next.
        let usual = abs(offset) > 120 ? min(shownPartial(key), 2) : shownPartial(key)
        if let found = reading(partial ?? usual) { return found.reading }
        // Some strings lack that partial. Once a note is recognised, its loudest one will do.
        guard !isLocked, partial == nil else { return nil }
        return (1...6).compactMap(reading).max { $0.level < $1.level }?.reading
    }

    /// Strength of partials 1 to 10 of a key, in dB. Nil where none is heard.
    public static func partialLevels(_ spectrum: Spectrum, curve: TuningCurve, key: Int) -> [Double?] {
        (1...10).map { spectrum.peak(near: curve.partial(key, $0), cents: searchRange)?.level }
    }

    private static func detect(_ spectrum: Spectrum, _ curve: TuningCurve) -> Int? {
        func strength(_ peak: Peak?) -> Double { peak.map { pow(10, $0.level / 40) } ?? 0 }
        let hum = [50.0, 60].filter { mains in
            [mains, 2 * mains].contains { spectrum.peak(near: $0, cents: 10) != nil }
        }
        var best: Int?
        var bestScore = 0.05
        for key in curve.keys {
            var score = 0.0
            var found: [Double] = []
            for n in 1...6 {
                let partial = curve.partial(key, n)
                let peak = spectrum.peak(near: partial, cents: searchRange)
                if let peak { found.append(peak.frequency) } else if partial < spectrum.limit { score -= 0.02 }
                // A peak between partials means the real note is an octave lower.
                let between = spectrum.peak(near: curve.targets[key] * (Double(n) - 0.5), cents: searchRange)
                score += strength(peak) - 0.6 * strength(between)
            }
            guard score > bestScore else { continue }
            // Low down, a lone tone or exact multiples of the mains frequency are hum. Real strings run sharp of them.
            if key < 60, found.count < 2 || hum.contains(where: { isHum(found, mains: $0) }) { continue }
            (best, bestScore) = (key, score)
        }
        return best
    }

    private static func isHum(_ frequencies: [Double], mains: Double) -> Bool {
        frequencies.allSatisfy { frequency in
            let multiple = max(1, (frequency / mains).rounded()) * mains
            return abs(1200 * log2(frequency / multiple)) < 6
        }
    }
}

/// Waits for a reading to settle, so a string being turned or a passing sound is not written down.
public struct SettledReading: Sendable {
    static let count = 6
    static let spread = 1.0
    private var recent: [Reading] = []

    public init() {}

    /// The settled value, once the same key has held still for about half a second.
    public mutating func add(_ reading: Reading?) -> Reading? {
        guard let reading else {
            recent = []
            return nil
        }
        if recent.last?.key != reading.key { recent = [] }
        recent.append(reading)
        recent.removeFirst(max(0, recent.count - Self.count))
        let cents = recent.map(\.cents).sorted()
        guard cents.count == Self.count, cents.last! - cents.first! <= Self.spread else { return nil }
        return Reading(key: reading.key, cents: cents[Self.count / 2], partial: reading.partial)
    }
}

/// Finds how far a sound device's clock is off, by listening to a tone of known pitch.
public struct Calibration: Sendable {
    public enum State: Equatable, Sendable { case listening(Int), done(Double), failed }

    static let needed = 20
    static let timeLimit = 15.0
    public static let range = -20.0...20

    public let reference: Double
    public private(set) var state = State.listening(0)
    private var readings: [Double] = []

    public init(reference: Double) { self.reference = reference }

    /// `spectrum` must be made without any calibration.
    public mutating func add(_ spectrum: Spectrum, elapsed: TimeInterval) {
        guard case .listening = state else { return }
        if let peak = spectrum.peak(near: reference, cents: 30) {
            readings.append(1200 * log2(reference / peak.frequency))
            readings.removeFirst(max(0, readings.count - Self.needed))
        } else {
            readings = []
        }
        let sorted = readings.sorted()
        if sorted.count == Self.needed, sorted.last! - sorted.first! < 0.5, Self.range.contains(sorted[Self.needed / 2]) {
            state = .done(sorted[Self.needed / 2])
        } else {
            state = elapsed >= Self.timeLimit ? .failed : .listening(readings.count)
        }
    }
}
