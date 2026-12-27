import Foundation
import TuningEngine

/// SplitMix64: fixed seeds make every run identical.
public struct SeededRandom: RandomNumberGenerator {
    public var state: UInt64
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

public let normalCurve = TuningCurve(Piano())
public let analyzer = SpectrumAnalyzer()

/// Zero cents puts the first partial on the default curve's target.
public func simulatedNote(key: Int, cents: Double = 0, stiffness: Double? = nil, sampleRate: Double = 48_000,
                   count: Int = SpectrumAnalyzer.blockSize, noise: Double = 0.003, seed: UInt64 = 1) -> [Float] {
    let b = stiffness ?? normalCurve.stiffness(key)
    let base = normalCurve.partial(key, 1) / (1 + b).squareRoot() * pow(2, cents / 1200)
    let decay = 6 * pow(2, -Double(key) / 14)
    var random = SeededRandom(state: seed)
    var sound = [Double](repeating: 0, count: count)
    for n in 1...16 {
        let n = Double(n)
        let frequency = n * base * (1 + b * n * n).squareRoot()
        let phase = Double.random(in: 0..<2 * .pi, using: &random)
        guard frequency < 0.45 * sampleRate else { continue }
        for i in 0..<count {
            let t = Double(i) / sampleRate
            sound[i] += pow(0.8, n) * exp(-t * n.squareRoot() / decay) * sin(2 * .pi * frequency * t + phase)
        }
    }
    let scale = 0.5 / sound.map(abs).max()!
    return sound.map { Float($0 * scale + noise * Double.random(in: -1...1, using: &random)) }
}

public func noiseBlock(_ level: Double = 0.003, seed: UInt64) -> [Float] {
    var random = SeededRandom(state: seed)
    return (0..<SpectrumAnalyzer.blockSize).map { _ in Float(level * Double.random(in: -1...1, using: &random)) }
}

public func sine(_ frequency: Double, level: Double, sampleRate: Double = 48_000) -> [Float] {
    (0..<SpectrumAnalyzer.blockSize).map { Float(level * sin(2 * .pi * frequency * Double($0) / sampleRate)) }
}
