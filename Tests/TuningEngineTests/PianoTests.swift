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
        XCTAssertThrowsError(try Piano(data: file(version: 2))) {
            XCTAssertEqual($0 as? PianoFileError, .newerVersion(2))
        }
        assertBadValue(file(a4: 399))
        assertBadValue(file(a4: 481))
        assertBadValue(file(stiffness: #"{"88":0.001}"#))
        assertBadValue(file(stiffness: #"{"-1":0.001}"#))
        assertBadValue(file(stiffness: #"{"12":0}"#))
        assertBadValue(file(stiffness: #"{"12":0.03}"#))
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
        for temperament in Temperament.allCases {
            XCTAssertEqual(temperament.offset(key: 48), 0, "\(temperament)")
        }
        XCTAssertEqual(Temperament.werckmeister3.offset(key: 51), 11.7, accuracy: 1e-9)
    }
}
