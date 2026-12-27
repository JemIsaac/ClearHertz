import XCTest
import TestSupport
@testable import TuningEngine

final class StiffnessMeasurementTests: XCTestCase {
    private func measure(key: Int, cents: Double = 0, truth: Double, piano: Piano = Piano()) -> Double? {
        let sound = analyzer.spectrum(simulatedNote(key: key, cents: cents, stiffness: truth), sampleRate: 48_000)
        var measurement = StiffnessMeasurement(key: key, piano: piano)
        for i in 1...5 { measurement.add(sound, elapsed: Double(i) / 10) }
        guard case .done(let value) = measurement.state else { return nil }
        return value
    }

    private func assertMeasures(key: Int, cents: Double = 0, truth: Double, within share: Double,
                                piano: Piano = Piano(), line: UInt = #line) {
        guard let value = measure(key: key, cents: cents, truth: truth, piano: piano) else {
            return XCTFail("key \(key), \(truth): no result", line: line)
        }
        XCTAssertEqual(value / truth, 1, accuracy: share, "key \(key), \(truth)", line: line)
    }

    func testMeasuresTrueValue() {
        for key in 0...60 {
            for factor in [0.5, 1, 2] {
                assertMeasures(key: key, truth: factor * normalCurve.stiffness(key), within: 0.05)
            }
        }
    }

    func testHighKeys() {
        for key in 61..<88 where normalCurve.partial(key, 4) < 21_600 {
            assertMeasures(key: key, truth: normalCurve.stiffness(key), within: 0.15)
        }
    }

    func testFlatString() {
        assertMeasures(key: 36, cents: -60, truth: normalCurve.stiffness(36), within: 0.05)
    }

    func testNeedsFive() {
        let sound = analyzer.spectrum(simulatedNote(key: 36), sampleRate: 48_000)
        var measurement = StiffnessMeasurement(key: 36, piano: Piano())
        for _ in 1...4 { measurement.add(sound, elapsed: 1) }
        XCTAssertEqual(measurement.state, .collecting(4))
        measurement.add(sound, elapsed: 1)
        guard case .done = measurement.state else { return XCTFail("\(measurement.state)") }
    }

    func testTimesOut() {
        let silence = analyzer.spectrum([], sampleRate: 48_000)
        var measurement = StiffnessMeasurement(key: 36, piano: Piano())
        measurement.add(silence, elapsed: 14.9)
        XCTAssertEqual(measurement.state, .collecting(0))
        measurement.add(silence, elapsed: 15)
        XCTAssertEqual(measurement.state, .timedOut)
    }

    func testMeasureAgain() {
        var piano = Piano()
        piano.stiffness = [36: 0.02]
        assertMeasures(key: 36, truth: normalCurve.stiffness(36), within: 0.05, piano: piano)
    }
}
