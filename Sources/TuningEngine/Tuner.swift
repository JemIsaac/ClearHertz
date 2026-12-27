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
        func strength(_ frequency: Double) -> Double {
            spectrum.peak(near: frequency, cents: searchRange).map { pow(10, $0.level / 40) } ?? 0
        }
        var best: Int?
        var bestScore = 0.05
        for key in 0..<88 {
            var score = 0.0
            var found = 0
            for n in 1...6 {
                let partial = curve.partial(key, n)
                let level = strength(partial)
                if level > 0 { found += 1 } else if partial < spectrum.limit { score -= 0.02 }
                // A peak between partials means the real note is an octave lower.
                score += level - 0.6 * strength(curve.targets[key] * (Double(n) - 0.5))
            }
            // A lone tone low down is mains hum, not a string.
            guard key >= 60 || found >= 2 else { continue }
            if score > bestScore { (best, bestScore) = (key, score) }
        }
        return best
    }
}
