import XCTest
@testable import TuningEngine

final class PianoTests: XCTestCase {
    func testRoundTrip() throws {
        var piano = Piano()
        piano.name = "Upright"
        piano.a4 = 442.5
        piano.style = .pureTwelfths
        piano.temperament = .vallotti
        piano.stiffness = [12: 0.00021]
        piano.partialLevels = [12: [0, -3.5, -10]]
        piano.highestKey = 84
        piano.style.weights[.fifth6] = 4
        piano.temperament.offsets[3] = -1.25
        piano.details.maker = "Example"
        var record = TuningRecord(date: Date(timeIntervalSince1970: 1_800_000_000.7), piano: piano)
        record.found = [48: -12.5]
        piano.history = [record]
        XCTAssertEqual(try Piano(data: piano.encoded()), piano)
    }

    func testPrototypeFile() throws {
        var expected = Piano()
        expected.name = "Upright"
        expected.a4 = 442
        expected.stiffness = [12: 0.00021]
        let text = Data(#"{"name":"Upright","a4":"442","B":{"12":0.00021}}"#.utf8)
        let number = Data(#"{"name":"Upright","a4":442,"B":{"12":0.00021}}"#.utf8)
        XCTAssertEqual(try Piano(prototypeData: text), expected)
        XCTAssertEqual(try Piano(prototypeData: number), expected)
    }

    private func file(version: Int = 1, a4: Double = 440, stiffness: String = "{}") -> Data {
        Data(#"{"version":\#(version),"name":"","a4":\#(a4),"style":"balanced","temperament":"equal","stiffness":\#(stiffness)}"#.utf8)
    }

    private func assertBadValue(_ data: Data, line: UInt = #line) {
        XCTAssertThrowsError(try Piano(data: data), line: line) {
            guard case PianoFileError.badValue = $0 else { return XCTFail("\($0)", line: line) }
        }
    }

    func testRefusesBadFiles() {
        XCTAssertNoThrow(try Piano(data: file()))
        for text in ["hello", "{}"] {
            XCTAssertThrowsError(try Piano(data: Data(text.utf8))) {
                XCTAssertEqual($0 as? PianoFileError, .notAPianoFile)
            }
            XCTAssertThrowsError(try Piano(prototypeData: Data(text.utf8))) {
                XCTAssertEqual($0 as? PianoFileError, .notAPianoFile)
            }
        }
        XCTAssertThrowsError(try Piano(data: file(version: 3))) {
            XCTAssertEqual($0 as? PianoFileError, .newerVersion(3))
        }
        assertBadValue(file(a4: 399))
        assertBadValue(file(a4: 481))
        assertBadValue(file(stiffness: #"{"88":0.001}"#))
        assertBadValue(file(stiffness: #"{"-1":0.001}"#))
        assertBadValue(file(stiffness: #"{"12":0}"#))
        assertBadValue(file(stiffness: #"{"12":0.03}"#))
    }

    func testFilesFromTheFirstBetaStillOpen() throws {
        let data = Data(#"{"version":1,"name":"Old","a4":441,"style":"cleanOctaves","temperament":"vallotti","stiffness":{"12":0.0002}}"#.utf8)
        let piano = try Piano(data: data)
        XCTAssertEqual(piano.name, "Old")
        XCTAssertEqual(piano.a4, 441)
        XCTAssertEqual(piano.style, .pureOctaves)
        XCTAssertEqual(piano.temperament, .vallotti)
        XCTAssertEqual(piano.stiffness, [12: 0.0002])
        XCTAssertEqual(piano.keys, 0...87)
    }

    func testRefusesBadNewValues() throws {
        let changes: [(inout Piano) -> Void] = [
            { $0.highestKey = 30 }, { $0.lowestKey = 40 }, { $0.temperament.offsets = [0] }, { $0.temperament.offsets[2] = 90 },
            { $0.style.weights = [:] }, { $0.style.weights[.octave2] = -1 }, { $0.bassStretch = 500 },
            { $0.overpull.bass = 400 }, { $0.partialLevels = [90: [0]] }, { $0.temperamentRoot = 12 },
        ]
        for (index, change) in changes.enumerated() {
            var piano = Piano()
            change(&piano)
            let data = try piano.encoded()
            XCTAssertThrowsError(try Piano(data: data), "change \(index)")
        }
    }

    func testClampA4() {
        XCTAssertEqual(Piano.clampA4(100), 400)
        XCTAssertEqual(Piano.clampA4(440), 440)
        XCTAssertEqual(Piano.clampA4(999), 480)
        XCTAssertEqual(Piano.clampA4(.nan), 440)
    }

    func testNoteNames() {
        XCTAssertEqual([0, 48, 49, 87].map(noteName), ["A0", "A4", "A♯4", "C8"])
    }

    func testTemperamentsLeaveAAlone() {
        for temperament in Temperament.presets {
            XCTAssertTrue(temperament.isUsable, temperament.name)
            for root in 0..<12 { XCTAssertEqual(temperament.offset(key: 48, root: root), 0, temperament.name) }
        }
        // Starting on D, the step from D to E is what C to D was.
        let some = Temperament.werckmeister3
        XCTAssertEqual(some.offset(key: 55, root: 2) - some.offset(key: 53, root: 2),
                       some.offset(key: 53) - some.offset(key: 51), accuracy: 1e-9)
        XCTAssertEqual(Set(Temperament.presets.map(\.name)).count, Temperament.presets.count)
    }

    /// Published tables, C to B, in cents from equal temperament with A at 0.
    func testTemperamentsMatchPublishedTables() {
        let tables: [(Temperament, [Double])] = [
            (.werckmeister3, [11.7, 2.0, 3.9, 5.9, 2.0, 9.8, 0, 7.8, 3.9, 0, 7.8, 3.9]),
            (.kirnberger3, [10.3, 0.5, 3.4, 4.4, -3.4, 8.3, 0.5, 6.8, 2.4, 0, 6.4, -1.5]),
            (.vallotti, [5.9, 0, 2.0, 3.9, -2.0, 7.8, -2.0, 3.9, 2.0, 0, 5.9, -3.9]),
            (Temperament.presets.first { $0.name == "Meantone 1/4 comma" }!,
             [10.3, -13.7, 3.4, 20.5, -3.4, 13.7, -10.3, 6.8, -17.1, 0, 17.1, -6.8]),
        ]
        for (temperament, table) in tables {
            for (note, cents) in table.enumerated() {
                XCTAssertEqual(temperament.offset(key: 39 + note), cents, accuracy: 0.06, "\(temperament.name) \(pitchNames[note])")
            }
        }
    }
}
