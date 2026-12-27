import Foundation

/// How much further to go than the target, as a percentage of the change, because the rest of the piano will pull it back.
public struct Overpull: Codable, Hashable, Sendable {
    public static let range = 0.0...50

    public var bass = 10.0
    public var tenor = 20.0
    public var treble = 30.0

    public init() {}

    func percent(_ key: Int) -> Double {
        let known = [0: bass, 40: tenor, 75: treble]
        return interpolate(known)![key]
    }
}

/// A rough first pass for a piano far from pitch. Made from how far off its keys were found.
public struct PitchRaise: Equatable, Sendable {
    /// More than this risks breaking strings.
    public static let limit = 30.0

    /// Cents each key was off, estimated for keys that were not played.
    public let found: [Double]
    /// Cents above (or below) the target to tune each key to.
    public let overpull: [Double]

    /// Nil until at least one key has been played.
    public init?(found: [Int: Double], overpull settings: Overpull) {
        guard let all = interpolate(found) else { return nil }
        self.found = all
        overpull = (0..<88).map { key in
            // Neighbours are what will pull it back, so what matters is the change around the key.
            let around = all[max(0, key - 6)...min(87, key + 6)]
            let change = -around.reduce(0, +) / Double(around.count)
            return min(max(change * settings.percent(key) / 100, -Self.limit), Self.limit)
        }
    }
}
