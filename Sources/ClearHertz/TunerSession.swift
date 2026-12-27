import Foundation
import Observation
import TuningEngine

/// Everything one tuner window knows. Screens read it; sound is fed in through `apply`.
@MainActor @Observable
final class TunerSession {
    var piano: Piano {
        didSet { if piano != oldValue { pianoChanged(from: oldValue) } }
    }
    private(set) var curve: TuningCurve
    /// What to tune to now: the curve, plus the overpull during a pitch raise.
    private(set) var target: TuningCurve
    private(set) var key = 48
    private(set) var reading: Reading?
    private(set) var isLocked = false
    private(set) var measurement: StiffnessMeasurement.State?
    private(set) var message: String?
    /// The latest sound, for the graphs.
    private(set) var spectrum: Spectrum?
    /// Which partial to read, or nil to let the app choose.
    var partial: Int?
    var isShowingScan = false

    private(set) var scan: PianoScan?
    /// Set when a scan finishes, until its results are closed.
    private(set) var scanned: PianoScan?
    private(set) var raise: PitchRaise?
    /// Cents from the curve that each key was first heard at, and last heard at, on this visit.
    private(set) var found: [Int: Double] = [:]
    private(set) var left: [Int: Double] = [:]

    @ObservationIgnored private var measuring: StiffnessMeasurement?
    @ObservationIgnored private var measuringSince: TimeInterval?
    @ObservationIgnored private var settling = SettledReading()

    init(piano: Piano) {
        self.piano = piano
        let curve = TuningCurve(piano)
        self.curve = curve
        target = curve
    }

    private func pianoChanged(from old: Piano) {
        if !piano.hasSameTuning(as: old) {
            let before = curve
            curve = TuningCurve(piano)
            // The strings have not moved, so how far off they are has.
            func move(_ cents: [Int: Double]) -> [Int: Double] {
                cents.reduce(into: [:]) { result, item in
                    let change = 1200 * log2(before.partial(item.key, 1) / curve.partial(item.key, 1))
                    result[item.key] = item.value + change
                }
            }
            found = move(found)
            left = move(left)
            key = clamp(key)
        }
        if raise != nil { raise = PitchRaise(found: found, overpull: piano.overpull) }
        updateTarget()
    }

    private func updateTarget() {
        target = raise.map { curve.shifted(by: $0.overpull) } ?? curve
    }

    private func clamp(_ key: Int) -> Int { min(max(key, piano.lowestKey), piano.highestKey) }

    // MARK: Choosing a key

    /// Chooses and locks a key.
    func select(_ key: Int) {
        self.key = clamp(key)
        isLocked = true
        reading = nil
        settling = SettledReading()
        cancelMeasuring()
    }

    func step(_ by: Int) { select(key + by) }

    func toggleLock() {
        isLocked.toggle()
        cancelMeasuring()
    }

    // MARK: Listening

    /// What the analysis needs to know, so it can run away from the main thread.
    struct Question: Sendable {
        let curve: TuningCurve
        let lockedKey: Int?
        let shift: [Double]?
        let partial: Int?

        func read(_ spectrum: Spectrum) -> Reading? {
            Tuner.read(spectrum, curve: curve, lockedKey: lockedKey, shift: shift, partial: partial)
        }
    }

    var question: Question {
        // During a raise, untouched keys are where they were found and tuned ones where they were left.
        let shift = raise.map { raise in
            (0..<88).map { (left[$0] ?? raise.found[$0]) - raise.overpull[$0] }
        }
        return Question(curve: target, lockedKey: isLocked ? key : nil, shift: shift, partial: partial)
    }

    func receive(_ spectrum: Spectrum, at time: TimeInterval) {
        apply(question.read(spectrum), spectrum, at: time)
    }

    /// Takes a finished analysis. It may be a moment old, so a result for another key is dropped.
    func apply(_ reading: Reading?, _ spectrum: Spectrum?, at time: TimeInterval) {
        if let spectrum { self.spectrum = spectrum }
        if scan != nil {
            if let spectrum { continueScan(spectrum, at: time) }
            return
        }
        if isLocked, let reading, reading.key != key { return }
        self.reading = reading
        if let reading { key = reading.key }
        if let settled = settling.add(reading) {
            let cents = settled.cents + (raise?.overpull[settled.key] ?? 0)
            if found[settled.key] == nil { found[settled.key] = cents }
            left[settled.key] = cents
        }
        if let spectrum { continueMeasuring(spectrum, at: time) }
    }

    /// Called when listening ends, so nothing old stays on screen.
    func stopped() {
        reading = nil
        spectrum = nil
        settling = SettledReading()
        if measuring != nil { cancelMeasuring() }
    }

    // MARK: Measuring one string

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

    func forgetMeasurement(of key: Int) {
        piano.stiffness[key] = nil
        piano.partialLevels[key] = nil
    }

    private func continueMeasuring(_ spectrum: Spectrum, at time: TimeInterval) {
        guard measuring != nil else { return }
        let start = measuringSince ?? time
        measuringSince = start
        measuring?.add(spectrum, elapsed: time - start)
        guard let finished = measuring else { return }
        measurement = finished.state
        switch finished.state {
        case .collecting:
            return
        case .done(let value):
            store(key, value, finished.levels)
            message = "\(noteName(key)) measured."
        case .timedOut:
            message = "Could not measure \(noteName(key)). Play louder, or move the microphone closer, and try again."
        }
        measuring = nil
    }

    private func store(_ key: Int, _ stiffness: Double, _ levels: [Double]) {
        // One change, so one undo.
        var piano = piano
        piano.stiffness[key] = stiffness
        piano.partialLevels[key] = levels
        self.piano = piano
    }

    // MARK: Scanning the piano

    func startScan(everyKey: Bool, pitchOnly: Bool) {
        cancelMeasuring()
        raise = nil
        updateTarget()
        scanned = nil
        reading = nil
        let keys = everyKey ? Array(piano.keys) : PianoScan.sampleKeys(in: piano.keys)
        scan = PianoScan(keys: keys, measuresStiffness: !pitchOnly)
        followScan()
    }

    func skipInScan() {
        scan?.skip()
        followScan()
    }

    func goBackInScan() {
        scan?.back()
        followScan()
    }

    /// Ends the scan early. What was measured is kept.
    func finishScan() {
        scanned = scan
        scan = nil
        isLocked = false
        reading = nil
    }

    func closeScan() {
        if scan != nil { finishScan() }
        scanned = nil
    }

    private func followScan() {
        guard let scan else { return }
        if let next = scan.key { key = next } else { finishScan() }
    }

    private func continueScan(_ spectrum: Spectrum, at time: TimeInterval) {
        guard let done = scan?.add(spectrum, piano: piano, curve: curve, at: time) else { return }
        if let result = scan?.results[done] {
            if let stiffness = result.stiffness { store(done, stiffness, result.levels) }
            let cents = 1200 * log2(result.pitch / curve.partial(done, 1))
            found[done] = cents
            left[done] = cents
        }
        followScan()
    }

    /// How far off the piano is on average, or nil if nothing has been heard.
    var averageFound: Double? { average(found) }

    // MARK: Pitch raise

    var canRaise: Bool { !found.isEmpty }

    func startRaise() {
        raise = PitchRaise(found: found, overpull: piano.overpull)
        reading = nil
        settling = SettledReading()
        updateTarget()
    }

    /// Keeps a record of the raise, then starts afresh for the fine tuning.
    func finishRaise(at date: Date = Date()) {
        saveVisit(at: date)
        raise = nil
        reading = nil
        updateTarget()
    }

    // MARK: History

    /// A pitch raise saves its own record when it finishes.
    var canSaveVisit: Bool { !left.isEmpty }

    func saveVisit(notes: String = "", at date: Date = Date()) {
        guard canSaveVisit else { return }
        var record = TuningRecord(date: date, piano: piano, isPitchRaise: raise != nil)
        record.found = found
        record.left = left
        record.notes = notes
        piano.history.insert(record, at: 0)
        found = [:]
        left = [:]
    }
}

func average(_ cents: [Int: Double]) -> Double? {
    cents.isEmpty ? nil : cents.values.reduce(0, +) / Double(cents.count)
}

/// "12.3 cents flat"
func describe(_ cents: Double) -> String {
    abs(cents) < 0.05 ? "exactly on target" : String(format: "%.1f cents %@", abs(cents), cents > 0 ? "sharp" : "flat")
}
