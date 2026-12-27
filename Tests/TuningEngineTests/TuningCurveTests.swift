import XCTest
@testable import TuningEngine

final class TuningCurveTests: XCTestCase {
    private func everySetting(_ body: (Piano) -> Void) {
        for style in TuningStyle.allCases {
            for temperament in Temperament.allCases {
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
                XCTAssertGreaterThan(targets[key], targets[key - 1], "\(piano.style) \(piano.temperament) key \(key)")
            }
        }
    }

    func testStretchDirection() {
        let curve = TuningCurve(Piano())
        XCTAssertEqual(curve.deviation(48), 0, accuracy: 1e-9)
        XCTAssertLessThan(curve.deviation(0), -5)
        XCTAssertGreaterThan(curve.deviation(87), 10)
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
