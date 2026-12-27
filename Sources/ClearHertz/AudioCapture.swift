import AVFoundation
import TuningEngine

/// Keeps the newest block of samples.
struct SampleRing {
    private var samples: [Float] = []
    private(set) var sampleRate = 0.0

    mutating func append(_ new: [Float], sampleRate: Double) {
        if sampleRate != self.sampleRate {
            samples = []
            self.sampleRate = sampleRate
        }
        samples += new
        samples.removeFirst(max(0, samples.count - SpectrumAnalyzer.blockSize))
    }

    var latest: [Float]? { samples.count == SpectrumAnalyzer.blockSize ? samples : nil }
}

/// Takes one channel out of interleaved sound.
func pickChannel(_ channel: Int, of channels: Int, from samples: [Float]) -> [Float] {
    guard channels > 1 else { return samples }
    return stride(from: min(max(channel, 0), channels - 1), to: samples.count, by: channels).map { samples[$0] }
}

/// Notices when a device is connected but sends nothing, which would otherwise look like a quiet room.
struct SoundWatch {
    enum Action { case fine, restart, giveUp }
    static let patience = 5.0

    private var lastSound: TimeInterval
    private var hasRestarted = false

    init(startedAt time: TimeInterval) { lastSound = time }

    mutating func heard(at time: TimeInterval) {
        lastSound = time
        hasRestarted = false
    }

    mutating func restarted(at time: TimeInterval) {
        lastSound = time
        hasRestarted = true
    }

    func check(at time: TimeInterval) -> Action {
        guard time - lastSound >= Self.patience else { return .fine }
        return hasRestarted ? .giveUp : .restart
    }
}

/// Listens to one input, and plays it through one output when monitoring.
final class AudioCapture: NSObject, AVCaptureAudioDataOutputSampleBufferDelegate, @unchecked Sendable {
    /// About 10 times a second, on a background queue: the newest block, its sample rate and the peak level (0 to 1).
    private let onBlock: @Sendable ([Float]?, Double, Float) -> Void
    private let session = AVCaptureSession()
    private let monitor = AVCaptureAudioPreviewOutput()
    /// Every use of `session` and `monitor` happens here, because starting and stopping are slow.
    private let control = DispatchQueue(label: "ClearHertz.audio.control")
    private let sampleQueue = DispatchQueue(label: "ClearHertz.audio.samples")
    private let channel: Int

    // Used only on sampleQueue.
    private var ring = SampleRing()
    private var peak: Float = 0
    private var sinceReport = 0

    init(deviceID: String, channel: Int, onBlock: @escaping @Sendable ([Float]?, Double, Float) -> Void) throws {
        self.channel = channel
        self.onBlock = onBlock
        super.init()
        guard let device = AVCaptureDevice(uniqueID: deviceID) else { throw AVError(.deviceNotConnected) }
        let input = try AVCaptureDeviceInput(device: device)
        let output = AVCaptureAudioDataOutput()
        output.audioSettings = [
            AVFormatIDKey: kAudioFormatLinearPCM,
            AVLinearPCMBitDepthKey: 32,
            AVLinearPCMIsFloatKey: true,
            AVLinearPCMIsNonInterleaved: false,
        ]
        output.setSampleBufferDelegate(self, queue: sampleQueue)
        guard session.canAddInput(input) else { throw AVError(.deviceNotConnected) }
        session.addInput(input)
        guard session.canAddOutput(output) else { throw AVError(.deviceNotConnected) }
        session.addOutput(output)
    }

    func start() {
        control.async { self.session.startRunning() }
    }

    func stop() {
        control.async { self.session.stopRunning() }
    }

    /// Nil turns monitoring off.
    func monitor(on outputID: String?, volume: Float, failed: @escaping @MainActor () -> Void) {
        control.async { [self] in
            let isAdded = session.outputs.contains(monitor)
            guard let outputID else {
                if isAdded { session.removeOutput(monitor) }
                return
            }
            monitor.outputDeviceUniqueID = outputID
            // Silent until the channels are chosen, so the others are never heard.
            monitor.volume = 0
            if !isAdded {
                guard session.canAddOutput(monitor) else {
                    Task { @MainActor in failed() }
                    return
                }
                session.addOutput(monitor)
            }
            defer { monitor.volume = volume }
            for connection in monitor.connections {
                let last = connection.audioChannels.count - 1
                for (index, audio) in connection.audioChannels.enumerated() {
                    audio.isEnabled = index == min(channel, last)
                }
            }
        }
    }

    func setVolume(_ volume: Float) {
        control.async { self.monitor.volume = volume }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let format = buffer.formatDescription?.audioStreamBasicDescription,
              let data = buffer.dataBuffer else { return }
        var interleaved = [Float](repeating: 0, count: data.dataLength / MemoryLayout<Float>.size)
        let copied = interleaved.withUnsafeMutableBytes {
            CMBlockBufferCopyDataBytes(data, atOffset: 0, dataLength: $0.count, destination: $0.baseAddress!)
        }
        guard copied == noErr else { return }
        let samples = pickChannel(channel, of: Int(format.mChannelsPerFrame), from: interleaved)

        ring.append(samples, sampleRate: format.mSampleRate)
        peak = samples.reduce(peak) { max($0, abs($1)) }
        sinceReport += samples.count
        guard Double(sinceReport) >= format.mSampleRate / 10 else { return }
        onBlock(ring.latest, format.mSampleRate, peak)
        sinceReport = 0
        peak = 0
    }
}
