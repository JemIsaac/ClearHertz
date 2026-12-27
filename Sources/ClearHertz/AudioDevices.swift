import AVFoundation
import CoreAudio

struct AudioDevice: Equatable, Identifiable {
    let id: String
    let name: String
    var channels = 1
    /// Nil when macOS cannot tell.
    var isHeadphones: Bool?
    var isBluetooth = false
}

enum AudioDevices {
    static func inputs() -> [AudioDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.microphone], mediaType: .audio, position: .unspecified)
            .devices
            .map { device in
                let format = device.activeFormat.formatDescription.audioStreamBasicDescription
                return AudioDevice(id: device.uniqueID, name: device.localizedName,
                                   channels: max(1, Int(format?.mChannelsPerFrame ?? 1)))
            }
    }

    static var defaultInputID: String? { AVCaptureDevice.default(for: .audio)?.uniqueID }

    static func outputs() -> [AudioDevice] {
        deviceIDs().compactMap { device in
            let channels = outputChannels(device)
            guard channels > 0,
                  let id = text(device, kAudioDevicePropertyDeviceUID),
                  let name = text(device, kAudioObjectPropertyName) else { return nil }
            let transport = number(device, kAudioDevicePropertyTransportType)
            let source = number(device, kAudioDevicePropertyDataSource, scope: kAudioObjectPropertyScopeOutput)
            return AudioDevice(
                id: id, name: name, channels: channels,
                isHeadphones: transport == kAudioDeviceTransportTypeBuiltIn ? builtInIsHeadphones(source) : nil,
                isBluetooth: transport == kAudioDeviceTransportTypeBluetooth || transport == kAudioDeviceTransportTypeBluetoothLE)
        }
    }

    static var defaultOutputID: String? {
        let system = AudioObjectID(kAudioObjectSystemObject)
        return number(system, kAudioHardwarePropertyDefaultOutputDevice).flatMap { text($0, kAudioDevicePropertyDeviceUID) }
    }

    /// The saved device if it is connected, otherwise the default one.
    static func resolve(_ saved: String?, in list: [AudioDevice], defaultID: String?) -> (device: AudioDevice?, wasMissing: Bool) {
        if let saved, let device = list.first(where: { $0.id == saved }) { return (device, false) }
        return (list.first { $0.id == defaultID } ?? list.first, saved != nil)
    }

    static func needsHowlWarning(_ output: AudioDevice) -> Bool { output.isHeadphones != true }

    // MARK: Core Audio

    private static func builtInIsHeadphones(_ source: UInt32?) -> Bool? {
        switch source {
        case 0x6864_706E: true  // 'hdpn'
        case 0x6973_706B: false  // 'ispk'
        default: nil
        }
    }

    private static func address(_ selector: AudioObjectPropertySelector,
                                _ scope: AudioObjectPropertyScope) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static func deviceIDs() -> [AudioObjectID] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var address = address(kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func number(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector,
                               scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal) -> UInt32? {
        var address = address(selector, scope)
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        return AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private static func text(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = address(selector, kAudioObjectPropertyScopeGlobal)
        var value: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(object, &address, 0, nil, &size, &value) == noErr else { return nil }
        return value?.takeRetainedValue() as String?
    }

    private static func outputChannels(_ device: AudioObjectID) -> Int {
        var address = address(kAudioDevicePropertyStreamConfiguration, kAudioObjectPropertyScopeOutput)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let memory = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { memory.deallocate() }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, memory) == noErr else { return 0 }
        let buffers = UnsafeMutableAudioBufferListPointer(memory.assumingMemoryBound(to: AudioBufferList.self))
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }
}
