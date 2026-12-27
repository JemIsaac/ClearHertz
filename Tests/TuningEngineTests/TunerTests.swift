import XCTest
import TestSupport
@testable import TuningEngine

final class TunerTests: XCTestCase {
    private func read(_ sound: [Float], sampleRate: Double = 48_000, locked: Int? = nil) -> Reading? {
        Tuner.read(analyzer.spectrum(sound, sampleRate: sampleRate), curve: normalCurve, lockedKey: locked)
    }

    private func assertCents(_ sound: [Float], key: Int, _ cents: Double, within accuracy: Double,
                             sampleRate: Double = 48_000, locked: Int? = nil, line: UInt = #line) {
        guard let reading = read(sound, sampleRate: sampleRate, locked: locked) else {
            return XCTFail("key \(key): no reading", line: line)
        }
        XCTAssertEqual(reading.key, key, line: line)
        XCTAssertEqual(reading.cents, cents, accuracy: accuracy, "key \(key)", line: line)
    }

    func testDetectsEveryKey() {
        for key in 0..<88 {
            for cents in [-20.0, 0, 20] {
                XCTAssertEqual(read(simulatedNote(key: key, cents: cents))?.key, key, "\(cents) cents")
            }
        }
    }

    func testLockedAccuracy() {
        for key in 0..<88 {
            for cents in [0, 5, -5, 40, -40.0] {
                assertCents(simulatedNote(key: key, cents: cents), key: key, cents, within: 0.1, locked: key)
            }
        }
    }

    func testLockedFarOff() {
        for key in [0, 24, 48, 72] {
            for cents in [-95.0, 95] {
                assertCents(simulatedNote(key: key, cents: cents), key: key, cents, within: 0.5, locked: key)
            }
        }
    }

    func testSilenceAndNoise() {
        let silence = [Float](repeating: 0, count: SpectrumAnalyzer.blockSize)
        for sound in [silence, noiseBlock(seed: 1), noiseBlock(seed: 2)] {
            XCTAssertNil(read(sound))
            for key in 0..<88 { XCTAssertNil(read(sound, locked: key), "key \(key)") }
        }
    }

    func testMainsHum() {
        for frequency in [50.0, 60] {
            XCTAssertNil(read(sine(frequency, level: 0.01)), "\(frequency) Hz")
        }
    }

    /// Hum from a cable or interface: every multiple of the mains frequency, plus faint noise.
    private func hum(_ mains: Double, level: Double, strengths: [Double]) -> [Float] {
        var sound = noiseBlock(0.0001, seed: 1)
        for (index, strength) in strengths.enumerated() {
            for (i, sample) in sine(mains * Double(index + 1), level: level * strength).enumerated() { sound[i] += sample }
        }
        return sound
    }

    func testRealHumIsNotANote() {
        let fading: [Double] = (0..<20).map { pow(0.8, Double($0)) }
        var odd: [Double] = []
        var even: [Double] = []
        for n in 1...20 {
            let isOdd = n % 2 == 1
            odd.append((isOdd ? 1.0 : 0.1) / Double(n))
            even.append(isOdd ? 0.3 : 2.0 / Double(n))
        }
        for mains in [50.0, 60, 50.1, 60.12] {
            for level in [0.01, 0.003, 0.001] {
                for strengths in [fading, odd, even] {
                    XCTAssertNil(read(hum(mains, level: level, strengths: strengths)), "\(mains) Hz at \(level)")
                }
            }
        }
    }

    func testNotesAreHeardOverHum() {
        for mains in [50.0, 60] {
            let fading: [Double] = (0..<20).map { pow(0.8, Double($0)) }
            let background = hum(mains, level: 0.003, strengths: fading)
            for key in 0..<88 {
                let sound = zip(simulatedNote(key: key), background).map { $0 + $1 }
                XCTAssertEqual(read(sound)?.key, key, "over \(mains) Hz")
            }
        }
    }

    func testSampleRates() {
        for rate in [16_000.0, 44_100, 96_000] {
            for key in [12, 48, 72] {
                assertCents(simulatedNote(key: key, sampleRate: rate), key: key, 0, within: 0.2, sampleRate: rate)
            }
        }
    }

    func testNoteStartsMidBlock() {
        let half = SpectrumAnalyzer.blockSize / 2
        var sound = simulatedNote(key: 40).map { $0 * 0.01 }
        let next = simulatedNote(key: 52)
        for i in 0..<half { sound[half + i] += next[i] }
        assertCents(sound, key: 52, 0, within: 1)
    }

    func testClipping() {
        for key in [12, 48, 72] {
            let clipped = simulatedNote(key: key).map { max(-1, min(1, $0 * 4)) }
            assertCents(clipped, key: key, 0, within: 0.5)
        }
    }
}
