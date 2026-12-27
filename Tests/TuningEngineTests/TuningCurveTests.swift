import XCTest
@testable import TuningEngine

final class TuningCurveTests: XCTestCase {
    private func everySetting(_ body: (Piano) -> Void) {
        for style in TuningStyle.presets {
            for temperament in Temperament.presets {
                var piano = Piano()
                piano.style = style
                piano.temperament = temperament
                body(piano)
            }
        }
    }

    func testA4IsExact() {
        everySetting { piano in
            for a4 in [400.0, 440, 480] {
                for stiffness in [[:], [48: 0.001]] {
                    var piano = piano
                    piano.a4 = a4
                    piano.stiffness = stiffness
                    XCTAssertEqual(TuningCurve(piano).partial(48, 1), a4, accuracy: 1e-9)
                }
            }
        }
    }

    func testRisesWithEveryKey() {
        everySetting { piano in
            let targets = TuningCurve(piano).targets
            XCTAssertEqual(targets.count, 88)
            for key in 1..<88 {
                XCTAssertGreaterThan(targets[key], targets[key - 1], "\(piano.style.name) \(piano.temperament.name) key \(key)")
            }
        }
    }

    func testStretchDirection() {
        let curve = TuningCurve(Piano())
        XCTAssertEqual(curve.deviation(48), 0, accuracy: 1e-9)
        XCTAssertLessThan(curve.deviation(0), -5)
        XCTAssertGreaterThan(curve.deviation(87), 10)
    }

    func testNoJumps() {
        for style in TuningStyle.presets {
            var piano = Piano()
            piano.style = style
            let curve = TuningCurve(piano)
            for key in 1..<87 {
                let bend = curve.deviation(key - 1) - 2 * curve.deviation(key) + curve.deviation(key + 1)
                XCTAssertLessThan(abs(bend), 0.3, "\(style.name) \(noteName(key))")
            }
        }
    }

    func testPureStylesArePure() throws {
        for (style, interval) in [(TuningStyle.pureTwelfths, TuningInterval.twelfth3), (.pureFifths, .fifth3), (.pureNineteenths, .nineteenth6)] {
            var piano = Piano()
            piano.style = style
            for key in 12..<48 {
                let error = try XCTUnwrap(TuningCurve(piano).error(of: interval, from: key))
                XCTAssertEqual(error.cents, 0, accuracy: 0.6, "\(style.name) \(noteName(key))")
            }
        }
    }

    func testExtraStretch() {
        var piano = Piano()
        piano.bassStretch = 10
        piano.trebleStretch = 5
        let (plain, stretched) = (TuningCurve(Piano()), TuningCurve(piano))
        XCTAssertEqual(stretched.deviation(0), plain.deviation(0) - 10, accuracy: 1e-6)
        XCTAssertEqual(stretched.deviation(87), plain.deviation(87) + 5, accuracy: 1e-6)
        XCTAssertEqual(stretched.deviation(48), 0, accuracy: 1e-9)
    }

    func testMissingKeysAreLeftOut() {
        var piano = Piano()
        piano.highestKey = 84
        let curve = TuningCurve(piano)
        XCTAssertNil(curve.error(of: .octave2, from: 73))
        XCTAssertNotNil(curve.error(of: .octave2, from: 72))
        piano.stiffness = [87: 0.02]
        XCTAssertEqual(TuningCurve(piano), curve, "a measurement of a missing key must not count")
    }

    func testMeasuredKeysAreUsed() {
        var piano = Piano()
        piano.stiffness = [12: 0.0004]
        XCTAssertEqual(TuningCurve(piano).stiffness(12), 0.0004, accuracy: 1e-12)
    }

    func testInterpolates() {
        let normal = TuningCurve(Piano())
        var piano = Piano()
        piano.stiffness = [12: 2 * normal.stiffness(12), 36: 2 * normal.stiffness(36)]
        XCTAssertEqual(TuningCurve(piano).stiffness(24), 2 * normal.stiffness(24), accuracy: 1e-12)
    }

    func testExtremeStiffness() {
        everySetting { piano in
            for stiffness in [[12: 0.02], [60: 0.00001]] {
                var piano = piano
                piano.stiffness = stiffness
                XCTAssertTrue(TuningCurve(piano).targets.allSatisfy { $0.isFinite && $0 > 0 })
            }
        }
    }
}
