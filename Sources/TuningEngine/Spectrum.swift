import Accelerate
import Foundation

public struct Peak: Equatable, Sendable {
    public let frequency: Double
    /// dB, where a full-scale sine is 0.
    public let level: Double
}

public struct Spectrum: Sendable {
    let levels: [Float]
    let binWidth: Double
    let sampleRate: Double

    /// Highest partial that can be trusted at this sample rate.
    var limit: Double { 0.45 * sampleRate }

    /// The loudest clear peak within `cents` of `frequency`.
    public func peak(near frequency: Double, cents: Double) -> Peak? {
        let spread = pow(2, cents / 1200)
        let first = max(1, Int((frequency / spread / binWidth).rounded(.up)))
        let last = min(Int(min(frequency * spread, limit) / binWidth), levels.count - 2)
        guard first <= last else { return nil }

        var best: Int?
        for i in first...last where levels[i] >= levels[i - 1] && levels[i] >= levels[i + 1] {
            if best == nil || levels[i] > levels[best!] { best = i }
        }
        guard let i = best, levels[i] >= -85 else { return nil }

        // Noise has peaks too: a real partial stands well above its surroundings.
        let reach = Int(60 / binWidth)
        let nearby = levels[max(0, i - reach)...min(levels.count - 1, i + reach)].sorted()
        guard levels[i] >= nearby[nearby.count / 2] + 12 else { return nil }

        // Beside a much louder tone, what looks like a peak is only that tone's edge.
        let shadow = 6 * SpectrumAnalyzer.fftSize / SpectrumAnalyzer.blockSize
        let loudest = levels[max(0, i - shadow)...min(levels.count - 1, i + shadow)].max()!
        guard loudest <= levels[i] + 24 else { return nil }

        let (left, middle, right) = (Double(levels[i - 1]), Double(levels[i]), Double(levels[i + 1]))
        let bend = left - 2 * middle + right
        let shift = bend == 0 ? 0 : 0.5 * (left - right) / bend
        return Peak(frequency: (Double(i) + shift) * binWidth, level: middle)
    }
}

extension Spectrum {
    /// The shape of the spectrum for drawing: the loudest level in each of `points` equal steps between two frequencies.
    /// Steps are equal in pitch, as on a piano.
    public func outline(from low: Double, to high: Double, points: Int) -> [Peak] {
        let step = pow(high / low, 1 / Double(points))
        return (0..<points).compactMap { point in
            let start = low * pow(step, Double(point))
            let first = Int(start / binWidth)
            guard first < levels.count else { return nil }
            let last = min(max(first, Int(start * step / binWidth)), levels.count - 1)
            let loudest = levels[first...last].max()!
            return Peak(frequency: start * step.squareRoot(), level: max(-100, Double(loudest)))
        }
    }
}

public final class SpectrumAnalyzer: @unchecked Sendable {  // only holds constants
    public static let blockSize = 32_768
    /// Four times the block: the extra points cut the worst bass error from 0.23 to about 0.02 cents.
    static let fftSize = 131_072

    private let log2Size: vDSP_Length = 17
    private let setup: FFTSetup
    private let window: [Float]

    public init() {
        setup = vDSP_create_fftsetup(log2Size, FFTRadix(kFFTRadix2))!
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized,
                             count: Self.blockSize, isHalfWindow: false)
    }

    deinit { vDSP_destroy_fftsetup(setup) }

    /// Uses the newest `blockSize` samples. Shorter input is padded with silence at the start.
    public func spectrum(_ samples: [Float], sampleRate: Double) -> Spectrum {
        let recent = samples.suffix(Self.blockSize)
        var padded = [Float](repeating: 0, count: Self.fftSize)
        padded.replaceSubrange((Self.blockSize - recent.count)..<Self.blockSize, with: recent)
        for i in 0..<Self.blockSize { padded[i] *= window[i] }

        let half = Self.fftSize / 2
        var real = [Float](repeating: 0, count: half)
        var imaginary = [Float](repeating: 0, count: half)
        var power = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { real in
            imaginary.withUnsafeMutableBufferPointer { imaginary in
                var split = DSPSplitComplex(realp: real.baseAddress!, imagp: imaginary.baseAddress!)
                padded.withUnsafeBytes {
                    vDSP_ctoz($0.bindMemory(to: DSPComplex.self).baseAddress!, 2, &split, 1, vDSP_Length(half))
                }
                vDSP_fft_zrip(setup, &split, 1, log2Size, FFTDirection(FFT_FORWARD))
                split.imagp[0] = 0  // vDSP packs the top frequency here
                vDSP_zvmags(&split, 1, &power, 1, vDSP_Length(half))
            }
        }
        // vDSP doubles its output, so a full-scale sine peaks at blockSize / 2.
        let fullScale = Float(Self.blockSize / 2)
        let levels = power.map { 10 * log10($0 / (fullScale * fullScale) + 1e-20) }
        return Spectrum(levels: levels, binWidth: sampleRate / Double(Self.fftSize), sampleRate: sampleRate)
    }
}
