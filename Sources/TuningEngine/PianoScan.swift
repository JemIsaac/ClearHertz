import Foundation

/// Goes through the piano key by key, noting how each string sounds. Moves on by itself after each one.
public struct PianoScan: Sendable {
    public enum State: Equatable, Sendable { case waiting, hearing, tryAgain, finished }

    public struct Result: Equatable, Sendable {
        /// First partial, in hertz.
        public let pitch: Double
        /// Nil when only the pitch was clear, as happens in the high treble.
        public let stiffness: Double?
        public let levels: [Double]
    }

    /// Every A and D♯.
    public static func sampleKeys(in keys: ClosedRange<Int>) -> [Int] { keys.filter { $0 % 6 == 0 } }

    static let hearingLimit = 4.0

    public let keys: [Int]
    /// False notes the pitch only, which is quicker.
    public let measuresStiffness: Bool
    public private(set) var position = 0
    public private(set) var state = State.waiting
    public private(set) var results: [Int: Result] = [:]

    /// Quietest since this key's turn began. A new note must rise well above it, so the last note's ringing does not count.
    private var quiet: Double?
    private var started: TimeInterval?
    private var measurement: StiffnessMeasurement?
    private var settling = SettledReading()
    private var pitch: Double?

    public init(keys: [Int], measuresStiffness: Bool) {
        self.keys = keys
        self.measuresStiffness = measuresStiffness
        if keys.isEmpty { state = .finished }
    }

    /// The key to play now.
    public var key: Int? { keys.indices.contains(position) ? keys[position] : nil }

    public mutating func skip() { move(to: position + 1) }

    /// Goes back to do the last key again.
    public mutating func back() {
        move(to: max(0, position - 1))
        if let key { results[key] = nil }
    }

    private mutating func move(to position: Int) {
        self.position = min(position, keys.count)
        quiet = nil
        listenAgain(key == nil ? .finished : .waiting)
    }

    private mutating func listenAgain(_ state: State) {
        self.state = state
        started = nil
        measurement = nil
        settling = SettledReading()
        pitch = nil
    }

    /// Returns the key just finished, if any.
    public mutating func add(_ spectrum: Spectrum, piano: Piano, curve: TuningCurve, at time: TimeInterval) -> Int? {
        guard let key else { return nil }
        // A piano is usually off by about as much as its neighbouring keys.
        let known = results.mapValues { $0.pitch }.reduce(into: [Int: Double]()) {
            $0[$1.key] = 1200 * log2($1.value / curve.partial($1.key, 1))
        }
        let shift = interpolate(known) ?? [Double](repeating: 0, count: 88)

        guard let started else {
            let now = loudness(spectrum, curve.shifted(by: shift), key)
            quiet = min(quiet ?? now, now)
            if now > -70, now >= quiet! + 10 {
                self.started = time
                state = .hearing
                if measuresStiffness { measurement = StiffnessMeasurement(key: key, piano: piano, cents: shift[key]) }
            }
            return nil
        }

        if let reading = settling.add(Tuner.read(spectrum, curve: curve, lockedKey: key, shift: shift)) {
            pitch = curve.partial(key, 1) * pow(2, reading.cents / 1200)
        }
        measurement?.add(spectrum, elapsed: time - started)
        if let measurement, case .done(let stiffness) = measurement.state {
            return finish(key, Result(pitch: measurement.pitch, stiffness: stiffness, levels: measurement.levels))
        }
        if let pitch, !measuresStiffness || time - started >= Self.hearingLimit {
            return finish(key, Result(pitch: pitch, stiffness: nil, levels: []))
        }
        if time - started >= Self.hearingLimit {
            quiet = nil
            listenAgain(.tryAgain)
        }
        return nil
    }

    private mutating func finish(_ key: Int, _ result: Result) -> Int {
        results[key] = result
        move(to: position + 1)
        return key
    }

    private func loudness(_ spectrum: Spectrum, _ curve: TuningCurve, _ key: Int) -> Double {
        (1...6).compactMap { spectrum.peak(near: curve.partial(key, $0), cents: Tuner.lockedRange)?.level }.max() ?? -100
    }
}
