import XCTest
import TestSupport
@testable import TuningEngine

final class PianoScanTests: XCTestCase {
    private let silence = analyzer.spectrum([], sampleRate: 48_000)
    private var time = 0.0

    private func note(_ key: Int, _ cents: Double = 0) -> Spectrum {
        analyzer.spectrum(simulatedNote(key: key, cents: cents), sampleRate: 48_000)
    }

    private func feed(_ scan: inout PianoScan, _ spectrum: Spectrum, times: Int) -> [Int] {
        (0..<times).compactMap { _ in
            time += 0.1
            return scan.add(spectrum, piano: Piano(), curve: normalCurve, at: time)
        }
    }

    func testScansAWholeFlatPiano() {
        let keys = PianoScan.sampleKeys(in: 0...84)
        XCTAssertEqual(keys.count, 15)
        XCTAssertEqual(keys.last, 84)
        for (measures, cents) in [(true, -20.0), (false, -60)] {
            var scan = PianoScan(keys: keys, measuresStiffness: measures)
            for key in keys {
                XCTAssertEqual(scan.key, key)
                XCTAssertEqual(feed(&scan, silence, times: 2), [])
                let done = feed(&scan, note(key, cents), times: 7)
                XCTAssertEqual(done, [key])
                guard let result = scan.results[key] else { return XCTFail("nothing for \(noteName(key))") }
                XCTAssertEqual(1200 * log2(result.pitch / normalCurve.partial(key, 1)), cents, accuracy: 1, noteName(key))
                XCTAssertEqual(result.stiffness != nil, measures)
            }
            XCTAssertEqual(scan.state, .finished)
        }
    }

    func testRingingNoteDoesNotCountForTheNextKey() {
        var scan = PianoScan(keys: [48, 49], measuresStiffness: false)
        _ = feed(&scan, silence, times: 1)
        XCTAssertEqual(feed(&scan, note(48), times: 60), [48])
        XCTAssertEqual(scan.key, 49)
        XCTAssertEqual(scan.state, .waiting)
    }

    func testSkipAndBack() {
        var scan = PianoScan(keys: [0, 6], measuresStiffness: false)
        scan.back()
        XCTAssertEqual(scan.key, 0)
        scan.skip()
        XCTAssertEqual(scan.key, 6)
        scan.skip()
        XCTAssertEqual(scan.state, .finished)
        XCTAssertNil(scan.key)
        scan.back()
        XCTAssertEqual(scan.key, 6)
        XCTAssertEqual(scan.state, .waiting)
    }

    func testMissingKeysAreNeverHeard() {
        var piano = Piano()
        piano.highestKey = 84
        XCTAssertNotEqual(Tuner.read(note(87), curve: TuningCurve(piano), lockedKey: nil)?.key, 87)
        XCTAssertEqual(Tuner.read(note(84), curve: TuningCurve(piano), lockedKey: nil)?.key, 84)
    }
}

final class PitchRaiseTests: XCTestCase {
    func testOverpull() throws {
        XCTAssertNil(PitchRaise(found: [:], overpull: Overpull()))
        let raise = try XCTUnwrap(PitchRaise(found: [24: -40, 48: -40], overpull: Overpull()))
        XCTAssertEqual(raise.found[0], -40)
        XCTAssertEqual(raise.overpull[0], 4, accuracy: 1e-9)
        XCTAssertEqual(raise.overpull[40], 8, accuracy: 1e-9)
        XCTAssertEqual(raise.overpull[80], 12, accuracy: 1e-9)
        let sharp = try XCTUnwrap(PitchRaise(found: [48: 40], overpull: Overpull()))
        XCTAssertEqual(sharp.overpull[40], -8, accuracy: 1e-9)
    }

    func testNeverPastTheLimit() throws {
        let raise = try XCTUnwrap(PitchRaise(found: [48: -300], overpull: Overpull()))
        XCTAssertEqual(raise.overpull.max(), PitchRaise.limit)
    }

    /// From where a string was found, all the way to just past its target.
    func testFollowsAStringUp() {
        for key in [6, 24, 45, 60, 78] {
            for found in [-60.0, -110, -180] {
                let shift = [Double](repeating: found, count: 88)
                for share in [1.0, 0.7, 0.4, 0, -0.1] {
                    let cents = found * share
                    let sound = analyzer.spectrum(simulatedNote(key: key, cents: cents), sampleRate: 48_000)
                    let reading = Tuner.read(sound, curve: normalCurve, lockedKey: key, shift: shift)
                    XCTAssertEqual(reading?.cents ?? 999, cents, accuracy: 1, "\(noteName(key)) found at \(found)")
                }
            }
        }
    }

    func testFindsNotesOnAFlatPiano() {
        let shift = [Double](repeating: -70, count: 88)
        for key in stride(from: 3, to: 88, by: 7) {
            let sound = analyzer.spectrum(simulatedNote(key: key, cents: -65), sampleRate: 48_000)
            let reading = Tuner.read(sound, curve: normalCurve, lockedKey: nil, shift: shift)
            XCTAssertEqual(reading?.key, key)
            XCTAssertEqual(reading?.cents ?? 999, -65, accuracy: 1)
        }
    }

    func testSettling() {
        var settling = SettledReading()
        for cents in [0.0, 5, 10, 10.1, 10.2, 10, 10.1] { XCTAssertNil(settling.add(Reading(key: 48, cents: cents))) }
        XCTAssertEqual(settling.add(Reading(key: 48, cents: 10))?.cents ?? 0, 10.1, accuracy: 0.11)
        XCTAssertNil(settling.add(Reading(key: 49, cents: 10)), "another key starts again")
    }

    func testCalibration() {
        var calibration = Calibration(reference: 440)
        // An input that makes 440 Hz look 3 cents flat.
        let sound = analyzer.spectrum(sine(440 * pow(2, -3.0 / 1200), level: 0.3), sampleRate: 48_000)
        for i in 1...20 { calibration.add(sound, elapsed: Double(i) / 10) }
        guard case .done(let cents) = calibration.state else { return XCTFail("\(calibration.state)") }
        XCTAssertEqual(cents, 3, accuracy: 0.05)

        var silent = Calibration(reference: 440)
        silent.add(analyzer.spectrum([], sampleRate: 48_000), elapsed: 15)
        XCTAssertEqual(silent.state, .failed)
    }
}
