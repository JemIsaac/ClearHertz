import TestSupport
import TuningEngine
import XCTest
@testable import ClearHertz

@MainActor
final class AppTests: XCTestCase {
    private let session = TunerSession(piano: Piano())
    private var time = 0.0

    private func play(_ key: Int, cents: Double = 0) {
        time += 0.1
        session.receive(analyzer.spectrum(simulatedNote(key: key, cents: cents), sampleRate: 48_000), at: time)
    }

    private func silence(_ seconds: Double = 0.1) {
        time += seconds
        session.receive(analyzer.spectrum([], sampleRate: 48_000), at: time)
    }

    func testStepStopsAtEnds() {
        session.select(87)
        session.step(1)
        XCTAssertEqual(session.key, 87)
        XCTAssertTrue(session.isLocked)
        session.select(0)
        session.step(-1)
        XCTAssertEqual(session.key, 0)
        session.select(500)
        XCTAssertEqual(session.key, 87)
    }

    func testUnlockedFollowsNotes() {
        play(48)
        XCTAssertEqual(session.key, 48)
        play(52, cents: 10)
        XCTAssertEqual(session.key, 52)
        XCTAssertEqual(session.reading?.cents ?? 99, 10, accuracy: 0.1)
    }

    func testLockedStays() {
        session.select(48)
        play(52)
        XCTAssertEqual(session.key, 48)
    }

    func testLateReadingForAnotherKeyIsIgnored() {
        session.select(48)
        session.apply(Reading(key: 52, cents: 0), analyzer.spectrum([], sampleRate: 48_000), at: 1)
        XCTAssertNil(session.reading)
        XCTAssertEqual(session.key, 48)
    }

    func testMeasureSavesResult() {
        session.select(36)
        session.measure()
        for _ in 1...5 { play(36) }
        guard case .done(let value) = session.measurement else { return XCTFail("\(String(describing: session.measurement))") }
        XCTAssertEqual(session.piano.stiffness[36], value)
        XCTAssertEqual(session.curve.stiffness(36), value, accuracy: 1e-12)
    }

    func testMeasureTimeoutMessage() {
        session.select(36)
        session.measure()
        silence()
        silence(15)
        XCTAssertEqual(session.measurement, .timedOut)
        XCTAssertTrue(session.message?.contains("louder") == true)
        XCTAssertTrue(session.piano.stiffness.isEmpty)
    }

    func testMovingAwayCancelsMeasuring() {
        session.select(36)
        session.measure()
        session.step(1)
        for _ in 1...5 { play(37) }
        XCTAssertNil(session.measurement)
        XCTAssertTrue(session.piano.stiffness.isEmpty)
    }

    func testSilenceClearsReading() {
        play(48)
        silence()
        XCTAssertNil(session.reading)
        XCTAssertEqual(session.key, 48)
    }

    func testChangingA4MovesTheCurve() {
        session.piano.a4 = 442
        XCTAssertEqual(session.curve.partial(48, 1), 442, accuracy: 1e-9)
    }

    func testAPianoWith85Keys() {
        session.select(87)
        session.piano.highestKey = 84
        XCTAssertEqual(session.key, 84)
        session.step(1)
        XCTAssertEqual(session.key, 84)
        session.startScan(everyKey: true, pitchOnly: true)
        XCTAssertEqual(session.scan?.keys.count, 85)
        XCTAssertEqual(session.scan?.keys.last, 84)
    }

    func testScanThenPitchRaiseThenHistory() {
        session.startScan(everyKey: false, pitchOnly: false)
        for key in session.scan?.keys ?? [] {
            silence()
            XCTAssertEqual(session.key, key)
            // The highest note may only give its pitch, which takes longer.
            for _ in 0..<45 where session.scan?.key == key { play(key, cents: -30) }
        }
        XCTAssertNil(session.scan)
        XCTAssertGreaterThan(session.piano.stiffness.count, 12)
        XCTAssertEqual(session.averageFound ?? 0, -30, accuracy: 3)

        session.startRaise()
        session.select(48)
        let overpull = session.raise?.overpull[48] ?? 0
        XCTAssertGreaterThan(overpull, 3)
        let gap = 1200 * log2(session.target.partial(48, 1) / normalCurve.partial(48, 1))
        play(48, cents: gap)
        XCTAssertEqual(session.reading?.cents ?? 99, 0, accuracy: 0.3, "in tune means at the overpulled target")
        for _ in 0..<6 { play(48, cents: gap) }
        XCTAssertEqual(session.left[48] ?? 99, overpull, accuracy: 0.3)

        session.finishRaise(at: Date(timeIntervalSince1970: 0))
        XCTAssertNil(session.raise)
        XCTAssertEqual(session.target, session.curve)
        XCTAssertEqual(session.piano.history.count, 1)
        XCTAssertTrue(session.piano.history[0].isPitchRaise)
        XCTAssertTrue(session.found.isEmpty)
    }

    func testReadingsMoveWithTheTarget() {
        for _ in 0..<6 { play(48) }
        XCTAssertEqual(session.found[48] ?? 99, 0, accuracy: 0.1)
        session.piano.a4 = 442
        XCTAssertEqual(session.found[48] ?? 99, -7.85, accuracy: 0.1)
    }

    func testRecordsDoNotDisturbTheTuning() {
        let before = session.curve
        session.piano.details.customer = "Someone"
        XCTAssertEqual(session.curve, before)
    }

    func testLibraryKeepsCustomStyles() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ClearHertzLibraryTests"))
        defaults.removePersistentDomain(forName: "ClearHertzLibraryTests")
        let library = Library(defaults: defaults)
        library.add(TuningStyle(name: "Mine", weights: [.octave4: 3]))
        library.add(TuningStyle(name: "Mine", weights: [.octave4: 5]))
        XCTAssertEqual(Library(defaults: defaults).styles, [TuningStyle(name: "Mine", weights: [.octave4: 5])])
    }

    func testTypingA4() {
        XCTAssertEqual(typedA4("442"), 442)
        XCTAssertEqual(typedA4(" 442.5 "), 442.5)
        XCTAssertEqual(typedA4("442,5"), 442.5)
        for unfinished in ["", "4", "44", "abc", "500", "nan", "4425"] { XCTAssertNil(typedA4(unfinished), unfinished) }
        XCTAssertEqual(finishedA4("500", current: 442), 480)
        XCTAssertEqual(finishedA4("4", current: 442), 442, "a half-typed number is not a wish for 400")
        XCTAssertEqual(finishedA4("abc", current: 442), 442)
        XCTAssertEqual(finishedA4("nan", current: 442), 442)
        XCTAssertEqual(finishedA4("441", current: 442), 441)
    }

    func testStatusWords() {
        XCTAssertEqual(tuningStatus(cents: 0.4), "In tune")
        XCTAssertEqual(tuningStatus(cents: 12.34), "12.3 cents sharp")
        XCTAssertEqual(tuningStatus(cents: -3), "3.0 cents flat")
        XCTAssertEqual(tuningStatus(cents: nil), "Listening…")
        XCTAssertEqual(tuningStatus(cents: nil, isListening: false), "Press Listen to start")
    }
}
