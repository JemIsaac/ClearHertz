import XCTest
import TestSupport
@testable import TuningEngine

final class SpectrumTests: XCTestCase {
    func testSineFrequency() throws {
        for frequency in [55, 440.3, 4186] {
            let spectrum = analyzer.spectrum(sine(frequency, level: 0.5), sampleRate: 48_000)
            let peak = try XCTUnwrap(spectrum.peak(near: frequency * 1.01, cents: 43))
            XCTAssertEqual(1200 * log2(peak.frequency / frequency), 0, accuracy: 0.05)
        }
    }

    func testSineLevel() throws {
        let spectrum = analyzer.spectrum(sine(1000, level: 1), sampleRate: 48_000)
        XCTAssertEqual(try XCTUnwrap(spectrum.peak(near: 1000, cents: 43)).level, 0, accuracy: 0.5)
    }

    func testSilenceAndNoise() {
        let silence = [Float](repeating: 0, count: SpectrumAnalyzer.blockSize)
        XCTAssertNil(analyzer.spectrum(silence, sampleRate: 48_000).peak(near: 440, cents: 43))
        for seed in 1...20 {
            let noise = analyzer.spectrum(noiseBlock(seed: UInt64(seed)), sampleRate: 48_000)
            XCTAssertNil(noise.peak(near: 440, cents: 43), "seed \(seed)")
        }
    }

    func testAboveLimit() {
        let spectrum = analyzer.spectrum(sine(3000, level: 0.5, sampleRate: 16_000), sampleRate: 16_000)
        XCTAssertNil(spectrum.peak(near: 8000, cents: 100))
        XCTAssertNil(spectrum.peak(near: 50_000, cents: 100))
    }

    func testShortBlock() throws {
        let short = Array(sine(440, level: 0.5).prefix(16_384))
        let peak = try XCTUnwrap(analyzer.spectrum(short, sampleRate: 48_000).peak(near: 440, cents: 43))
        XCTAssertEqual(peak.frequency, 440, accuracy: 0.05)
    }
}
