import Foundation

public struct Reading: Equatable, Sendable {
    public let key: Int
    /// Positive is sharp.
    public let cents: Double

    public init(key: Int, cents: Double) {
        self.key = key
        self.cents = cents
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
    public static func read(_ spectrum: Spectrum, curve: TuningCurve, lockedKey: Int?) -> Reading? {
        guard let key = lockedKey ?? detect(spectrum, curve) else { return nil }
        let target = curve.partial(key, shownPartial(key))
        let range = lockedKey == nil ? searchRange : lockedRange
        guard let peak = spectrum.peak(near: target, cents: range) else { return nil }
        return Reading(key: key, cents: 1200 * log2(peak.frequency / target))
    }

    private static func detect(_ spectrum: Spectrum, _ curve: TuningCurve) -> Int? {
        func strength(_ peak: Peak?) -> Double { peak.map { pow(10, $0.level / 40) } ?? 0 }
        let hum = [50.0, 60].filter { mains in
            [mains, 2 * mains].contains { spectrum.peak(near: $0, cents: 10) != nil }
        }
        var best: Int?
        var bestScore = 0.05
        for key in 0..<88 {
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
