import TuningEngine
import XCTest
@testable import ClearHertz

@MainActor
final class AudioTests: XCTestCase {
    private let mic = AudioDevice(id: "mic", name: "Built-in Microphone")
    private let interface = AudioDevice(id: "usb", name: "USB Interface", channels: 4)

    func testResolve() {
        let list = [mic, interface]
        var result = AudioDevices.resolve("usb", in: list, defaultID: "mic")
        XCTAssertEqual(result.device, interface)
        XCTAssertFalse(result.wasMissing)

        result = AudioDevices.resolve("gone", in: list, defaultID: "mic")
        XCTAssertEqual(result.device, mic)
        XCTAssertTrue(result.wasMissing)

        result = AudioDevices.resolve(nil, in: list, defaultID: "mic")
        XCTAssertEqual(result.device, mic)
        XCTAssertFalse(result.wasMissing)

        XCTAssertNil(AudioDevices.resolve("usb", in: [], defaultID: nil).device)
    }

    func testHowlWarning() {
        for (isHeadphones, warns) in [(true, false), (false, true), (nil, true)] as [(Bool?, Bool)] {
            let output = AudioDevice(id: "out", name: "Out", isHeadphones: isHeadphones)
            XCTAssertEqual(AudioDevices.needsHowlWarning(output), warns)
        }
    }

    func testRing() {
        let size = SpectrumAnalyzer.blockSize
        var ring = SampleRing()
        ring.append([Float](repeating: 1, count: size - 1), sampleRate: 48_000)
        XCTAssertNil(ring.latest)
        ring.append([2, 3], sampleRate: 48_000)
        XCTAssertEqual(ring.latest?.count, size)
        XCTAssertEqual(ring.latest?.suffix(3), [1, 2, 3])
        XCTAssertEqual(ring.latest?.first, 1)
        ring.append((0..<size).map(Float.init), sampleRate: 48_000)
        XCTAssertEqual(ring.latest, (0..<size).map(Float.init))
        ring.append([1], sampleRate: 44_100)
        XCTAssertNil(ring.latest)
    }

    func testPicksOneChannel() {
        let interleaved: [Float] = [1, 10, 2, 20, 3, 30]
        XCTAssertEqual(pickChannel(1, of: 2, from: interleaved), [10, 20, 30])
        XCTAssertEqual(pickChannel(0, of: 1, from: interleaved), interleaved)
        XCTAssertEqual(pickChannel(7, of: 2, from: interleaved), [10, 20, 30], "a missing channel uses the last one")
    }

    func testChoicesNeverStoreMonitoringOn() throws {
        let choices = AudioChoices(inputID: "usb", channel: 1, outputID: "out", volume: 0.3)
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(choices)) as? [String: Any]
        XCTAssertEqual(Set(json?.keys.map { $0 } ?? []), ["inputID", "channel", "outputID", "volume"])
    }

    func testChoicesAreRemembered() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "ClearHertzTests"))
        defaults.removePersistentDomain(forName: "ClearHertzTests")
        AudioController(defaults: defaults).choices.inputID = "usb"
        let next = AudioController(defaults: defaults)
        XCTAssertEqual(next.choices.inputID, "usb")
        XCTAssertFalse(next.isMonitoring)
    }

    func testOnlyOneWindowListens() {
        let audio = AudioController(defaults: UserDefaults())
        let first = TunerSession(piano: Piano())
        let second = TunerSession(piano: Piano())
        audio.claim(first)
        first.apply(Reading(key: 40, cents: 1), nil, at: 0)
        XCTAssertTrue(audio.isListening(first))
        audio.claim(second)
        XCTAssertFalse(audio.isListening(first))
        XCTAssertNil(first.reading, "a stopped window must not keep showing a reading")
        XCTAssertTrue(audio.isListening(second))
    }

    func testListingDevicesDoesNotCrash() {
        for device in AudioDevices.inputs() + AudioDevices.outputs() {
            XCTAssertFalse(device.id.isEmpty)
            XCTAssertGreaterThan(device.channels, 0, device.name)
        }
    }
}
