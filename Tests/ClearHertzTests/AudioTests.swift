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

    func testChoicesFromTheFirstBetaStillLoad() throws {
        let old = Data(#"{"inputID":"usb","channel":1,"volume":0.5}"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode(AudioChoices.self, from: old), AudioChoices(inputID: "usb", channel: 1))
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

    func testSilentDeviceIsRestartedOnceThenStopped() {
        var watch = SoundWatch(startedAt: 100)
        XCTAssertEqual(watch.check(at: 104), .fine)
        XCTAssertEqual(watch.check(at: 105), .restart)
        watch.restarted(at: 105)
        XCTAssertEqual(watch.check(at: 109), .fine)
        XCTAssertEqual(watch.check(at: 110), .giveUp)

        watch = SoundWatch(startedAt: 100)
        _ = watch.check(at: 105)
        watch.restarted(at: 105)
        watch.heard(at: 106)
        XCTAssertEqual(watch.check(at: 108), .fine)
        XCTAssertEqual(watch.check(at: 111), .restart, "sound came back, so it gets another chance")
    }

    func testInputChanges() {
        let list = [mic, interface]
        // Nothing chosen: follow the Mac.
        XCTAssertNil(AudioDevices.change(from: mic, choice: nil, in: list, defaultID: "mic"))
        XCTAssertEqual(AudioDevices.change(from: mic, choice: nil, in: list, defaultID: "usb"), "Now using USB Interface.")
        // Unplugged.
        XCTAssertEqual(AudioDevices.change(from: interface, choice: "usb", in: [mic], defaultID: "mic"),
                       "USB Interface was disconnected. Using Built-in Microphone.")
        XCTAssertEqual(AudioDevices.change(from: interface, choice: "usb", in: [], defaultID: nil),
                       "USB Interface was disconnected.")
        // The chosen one is back, or still missing.
        XCTAssertEqual(AudioDevices.change(from: mic, choice: "usb", in: list, defaultID: "mic"), "Now using USB Interface.")
        XCTAssertNil(AudioDevices.change(from: mic, choice: "usb", in: [mic], defaultID: "mic"))
    }

    func testNewInputStartsAtItsFirstChannel() {
        let audio = AudioController(defaults: UserDefaults())
        audio.choices = AudioChoices(inputID: "usb", channel: 3)
        audio.chooseInput("usb")
        XCTAssertEqual(audio.choices.channel, 3)
        audio.chooseInput("mic")
        XCTAssertEqual(audio.choices, AudioChoices(inputID: "mic", channel: 0))
    }

    func testMicrophoneStopsWhenItsWindowIsGone() {
        let audio = AudioController(defaults: UserDefaults())
        var session: TunerSession? = TunerSession(piano: Piano())
        audio.claim(session!)
        XCTAssertTrue(audio.isActive)
        session = nil
        audio.heard(nil, 48_000, 0, run: audio.run)
        XCTAssertFalse(audio.isActive)
    }

    func testListingDevicesDoesNotCrash() {
        for device in AudioDevices.inputs() + AudioDevices.outputs() {
            XCTAssertFalse(device.id.isEmpty)
            XCTAssertGreaterThan(device.channels, 0, device.name)
        }
    }
}
