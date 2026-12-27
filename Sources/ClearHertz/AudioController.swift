import AVFoundation
import Observation
import TuningEngine

/// Remembered on this Mac. Whether monitoring is on is deliberately not here: it always starts off.
struct AudioChoices: Codable, Equatable {
    var inputID: String?
    var channel = 0
    var outputID: String?
    var volume: Float = 0.5
    /// Cents to add to each input's readings, by device. Optional, so choices saved by older versions still load.
    var calibration: [String: Double]?
}

/// The app's one connection to sound devices. Only one window listens at a time.
@MainActor @Observable
final class AudioController {
    static let shared = AudioController()

    enum Problem: Equatable {
        case microphoneRefused, noInput
    }

    var choices: AudioChoices {
        didSet { if choices != oldValue { choicesChanged(from: oldValue) } }
    }
    private(set) var inputs: [AudioDevice] = []
    private(set) var outputs: [AudioDevice] = []
    /// The devices in use, which differ from the choices when a chosen one is missing.
    private(set) var input: AudioDevice?
    private(set) var output: AudioDevice?
    private(set) var isMonitoring = false
    var isConfirmingMonitoring = false
    /// While an Audio panel is open, the howl warning appears there instead of on the tuner window.
    var panelsShown = 0
    /// Peak level from 0 to 1.
    private(set) var level: Float = 0
    private(set) var isTooLoud = false
    private(set) var notice: String?
    var problem: Problem?
    private(set) var calibrating: Calibration?
    @ObservationIgnored private var calibratingSince: TimeInterval?

    private var listenerID: ObjectIdentifier?
    @ObservationIgnored private weak var listener: TunerSession?
    @ObservationIgnored private var capture: AudioCapture?
    /// Changes with every start, so late sound from an old device is ignored.
    @ObservationIgnored private(set) var run = 0
    @ObservationIgnored private var watch = SoundWatch(startedAt: 0)
    @ObservationIgnored private var stopWatchingJack: () -> Void = {}
    @ObservationIgnored private var isAnalysing = false
    @ObservationIgnored private var lastTooLoud = -Double.infinity
    @ObservationIgnored private let analyzer = SpectrumAnalyzer()
    @ObservationIgnored private let defaults: UserDefaults
    private static let defaultsKey = "audioChoices"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        choices = defaults.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode(AudioChoices.self, from: $0) } ?? AudioChoices()
    }

    // MARK: Listening

    var isActive: Bool { listenerID != nil }

    func isListening(_ session: TunerSession) -> Bool { listenerID == ObjectIdentifier(session) }

    func toggleListening(_ session: TunerSession) async {
        if isListening(session) { return stop() }
        problem = nil
        guard await AVCaptureDevice.requestAccess(for: .audio) else {
            problem = .microphoneRefused
            return
        }
        notice = nil
        claim(session)
        watch = SoundWatch(startedAt: now)
        startCapture()
    }

    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }

    /// Makes this the only listening window.
    func claim(_ session: TunerSession) {
        if listener !== session { listener?.stopped() }
        listener = session
        listenerID = ObjectIdentifier(session)
    }

    func stop(_ session: TunerSession) {
        if isListening(session) { stop() }
    }

    private func stop() {
        run += 1
        capture?.stop()
        capture = nil
        stopWatchingJack()
        stopWatchingJack = {}
        isMonitoring = false
        isConfirmingMonitoring = false
        calibrating = nil
        level = 0
        isTooLoud = false
        listener?.stopped()
        listener = nil
        listenerID = nil
    }

    private func startCapture() {
        run += 1
        let run = run
        capture?.stop()
        capture = nil
        refreshDevices()
        let wanted = AudioDevices.resolve(choices.inputID, in: inputs, defaultID: AudioDevices.defaultInputID)
        guard let device = wanted.device else {
            stop()
            problem = .noInput
            return
        }
        if wanted.wasMissing { notice = "The chosen input is not connected. Using \(device.name)." }
        input = device
        do {
            let capture = try AudioCapture(deviceID: device.id, channel: choices.channel) { [weak self] block, rate, peak in
                Task { @MainActor in self?.heard(block, rate, peak, run: run) }
            }
            capture.start()
            self.capture = capture
            if isMonitoring { applyMonitoring() }
            watchDevices(run: run)
        } catch {
            stop()
            notice = "\(device.name) could not be used. \(error.localizedDescription)"
        }
    }

    /// Sound from the microphone, about 10 times a second.
    func heard(_ block: [Float]?, _ sampleRate: Double, _ peak: Float, run: Int) {
        guard run == self.run else { return }
        // The window has gone, so the microphone must not stay on.
        guard let session = listener else { return stop() }
        let now = now
        watch.heard(at: now)
        level = peak
        if peak >= 0.9886 { lastTooLoud = now }  // -0.1 dB
        isTooLoud = now - lastTooLoud < 2

        // Skip this block if the last one is still being worked on.
        guard let block, !isAnalysing else { return }
        isAnalysing = true
        let (analyzer, question) = (analyzer, session.question)
        // A clock that runs fast makes everything sound flat, so correcting the rate corrects every note.
        let rate = calibrating == nil ? sampleRate * pow(2, calibrationCents / 1200) : sampleRate
        Task {
            let (spectrum, reading) = await Task.detached(priority: .userInitiated) {
                let spectrum = analyzer.spectrum(block, sampleRate: rate)
                return (spectrum, question.read(spectrum))
            }.value
            isAnalysing = false
            guard run == self.run else { return }
            if calibrating != nil { return calibrate(spectrum, at: now) }
            session.apply(reading, spectrum, at: now)
        }
    }

    // MARK: Calibration

    /// For the input in use.
    var calibrationCents: Double {
        get { input.flatMap { choices.calibration?[$0.id] } ?? 0 }
        set {
            guard let input else { return }
            let cents = min(max(newValue, Calibration.range.lowerBound), Calibration.range.upperBound)
            choices.calibration = (choices.calibration ?? [:]).merging([input.id: cents]) { $1 }
        }
    }

    func startCalibrating(reference: Double) {
        guard isActive else { return }
        calibrating = Calibration(reference: reference)
        calibratingSince = nil
    }

    func closeCalibration() { calibrating = nil }

    private func calibrate(_ spectrum: Spectrum, at time: TimeInterval) {
        guard case .listening = calibrating?.state else { return }
        let start = calibratingSince ?? time
        calibratingSince = start
        calibrating?.add(spectrum, elapsed: time - start)
        if case .done(let cents) = calibrating?.state { calibrationCents = cents }
    }

    // MARK: Devices

    func refreshDevices() {
        let (newInputs, newOutputs) = (AudioDevices.inputs(), AudioDevices.outputs())
        if newInputs != inputs { inputs = newInputs }
        if newOutputs != outputs { outputs = newOutputs }
        // While monitoring, the output must never change by itself.
        guard !isMonitoring else { return }
        let wanted = AudioDevices.resolve(choices.outputID, in: outputs, defaultID: AudioDevices.defaultOutputID).device
        if wanted != output { output = wanted }
    }

    // ponytail: checks twice a second instead of subscribing to Core Audio's many change events.
    private func watchDevices(run: Int) {
        Task {
            while run == self.run {
                try? await Task.sleep(for: .seconds(0.5))
                guard run == self.run else { return }
                refreshDevices()
                // Comparing the whole device also catches headphones pulled from a jack shared with the speakers.
                if isMonitoring, let output, !outputs.contains(output) {
                    stopMonitoring()
                    notice = "\(output.name) was disconnected, so monitoring is off."
                }
                if let input, let change = AudioDevices.change(
                    from: input, choice: choices.inputID, in: inputs, defaultID: AudioDevices.defaultInputID) {
                    watch = SoundWatch(startedAt: now)
                    startCapture()
                    if capture != nil { notice = change }
                    return
                }
                switch watch.check(at: now) {
                case .fine:
                    break
                case .restart:
                    watch.restarted(at: now)
                    startCapture()
                    return
                case .giveUp:
                    stop()
                    notice = "No sound is arriving from \(input?.name ?? "the microphone"). Check it is not in use by another app, then press Listen."
                    return
                }
            }
        }
    }

    /// A channel number only means something on the device it was chosen for.
    func chooseInput(_ id: String?) {
        guard id != choices.inputID else { return }
        var new = choices
        new.inputID = id
        new.channel = 0
        choices = new
    }

    private func choicesChanged(from old: AudioChoices) {
        if let data = try? JSONEncoder().encode(choices) { defaults.set(data, forKey: Self.defaultsKey) }
        if choices.outputID != old.outputID {
            // Off first: the new output may be a loudspeaker, which needs a warning.
            stopMonitoring()
            refreshDevices()
        }
        if choices.volume != old.volume { capture?.setVolume(choices.volume) }
        if capture != nil, choices.inputID != old.inputID || choices.channel != old.channel {
            notice = nil
            watch = SoundWatch(startedAt: now)
            startCapture()
        }
    }

    // MARK: Monitoring

    /// Turns monitoring off, or on after a warning if it could howl.
    func toggleMonitoring() {
        if isMonitoring { return stopMonitoring() }
        guard canMonitor else { return }
        if needsHowlWarning { isConfirmingMonitoring = true } else { startMonitoring() }
    }

    func startMonitoring() {
        guard capture != nil, let output else { return }
        isConfirmingMonitoring = false
        isMonitoring = true
        stopWatchingJack()
        stopWatchingJack = AudioDevices.watchJack(output.id) { [weak self] in
            guard let self, isMonitoring else { return }
            stopMonitoring()
            notice = "The headphone connection changed, so monitoring is off."
        }
        applyMonitoring()
    }

    private func stopMonitoring() {
        isConfirmingMonitoring = false
        guard isMonitoring else { return }
        stopWatchingJack()
        stopWatchingJack = {}
        isMonitoring = false
        applyMonitoring()
    }

    private func applyMonitoring() {
        capture?.monitor(on: isMonitoring ? output?.id : nil, volume: choices.volume) { [weak self] in
            self?.stopMonitoring()
            self?.notice = "Monitoring could not be started on this output."
        }
    }

    var canMonitor: Bool { isActive && output != nil }
    var needsHowlWarning: Bool { output.map(AudioDevices.needsHowlWarning) ?? false }
}
