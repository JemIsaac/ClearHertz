import Foundation
import Observation
import TuningEngine

/// Everything one tuner window knows. Screens read it; sound is fed in through `apply`.
@MainActor @Observable
final class TunerSession {
    var piano: Piano {
        didSet { if piano != oldValue { curve = TuningCurve(piano) } }
    }
    private(set) var curve: TuningCurve
    private(set) var key = 48
    private(set) var reading: Reading?
    private(set) var isLocked = false
    private(set) var measurement: StiffnessMeasurement.State?
    private(set) var message: String?

    @ObservationIgnored private var measuring: StiffnessMeasurement?
    @ObservationIgnored private var measuringSince: TimeInterval?

    init(piano: Piano) {
        self.piano = piano
        curve = TuningCurve(piano)
    }

    /// Chooses and locks a key.
    func select(_ key: Int) {
        self.key = min(max(key, 0), 87)
        isLocked = true
        reading = nil
        cancelMeasuring()
    }

    func step(_ by: Int) { select(key + by) }

    func toggleLock() {
        isLocked.toggle()
        cancelMeasuring()
    }

    func measure() {
        select(key)
        measuring = StiffnessMeasurement(key: key, piano: piano)
        measurement = measuring?.state
        message = "Play \(noteName(key)) and let it ring."
    }

    private func cancelMeasuring() {
        measuring = nil
        measuringSince = nil
        measurement = nil
        message = nil
    }

    func receive(_ spectrum: Spectrum, at time: TimeInterval) {
        apply(Tuner.read(spectrum, curve: curve, lockedKey: isLocked ? key : nil), spectrum, at: time)
    }

    /// Takes a finished analysis. It may be a moment old, so a result for another key is dropped.
    func apply(_ reading: Reading?, _ spectrum: Spectrum?, at time: TimeInterval) {
        if isLocked, let reading, reading.key != key { return }
        self.reading = reading
        if let reading { key = reading.key }
        if let spectrum { continueMeasuring(spectrum, at: time) }
    }

    /// Called when listening ends, so nothing old stays on screen.
    func stopped() {
        reading = nil
        if measuring != nil { cancelMeasuring() }
    }

    private func continueMeasuring(_ spectrum: Spectrum, at time: TimeInterval) {
        guard measuring != nil else { return }
        let start = measuringSince ?? time
        measuringSince = start
        measuring?.add(spectrum, elapsed: time - start)
        guard let state = measuring?.state else { return }
        measurement = state
        switch state {
        case .collecting:
            return
        case .done(let value):
            piano.stiffness[key] = value
            message = "\(noteName(key)) measured."
        case .timedOut:
            message = "Could not measure \(noteName(key)). Play louder, or move the microphone closer, and try again."
        }
        measuring = nil
    }
}
