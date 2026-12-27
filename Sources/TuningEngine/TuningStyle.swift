import Foundation

/// Two keys and the partials that should line up between them.
public enum TuningInterval: String, Codable, CaseIterable, Sendable, CodingKeyRepresentable {
    case octave2, octave4, octave6, fifth3, fifth6, fourth4, twelfth3, doubleOctave4, nineteenth6

    public var semitones: Int {
        switch self {
        case .octave2, .octave4, .octave6: 12
        case .fifth3, .fifth6: 7
        case .fourth4: 5
        case .twelfth3: 19
        case .doubleOctave4: 24
        case .nineteenth6: 31
        }
    }

    /// Partial of the lower key.
    public var lowPartial: Int {
        switch self {
        case .octave2: 2
        case .fifth3, .twelfth3: 3
        case .octave4, .fourth4, .doubleOctave4: 4
        case .octave6, .fifth6, .nineteenth6: 6
        }
    }

    /// Partial of the higher key.
    public var highPartial: Int {
        switch self {
        case .octave2, .twelfth3, .doubleOctave4, .nineteenth6: 1
        case .octave4, .fifth3: 2
        case .octave6, .fourth4: 3
        case .fifth6: 4
        }
    }

    public var title: String {
        let name = switch self {
        case .octave2, .octave4, .octave6: "Octave"
        case .fifth3, .fifth6: "Fifth"
        case .fourth4: "Fourth"
        case .twelfth3: "Twelfth"
        case .doubleOctave4: "Double octave"
        case .nineteenth6: "Nineteenth"
        }
        return "\(name) \(lowPartial):\(highPartial)"
    }
}

/// How much each interval counts when the stretch curve is worked out.
public struct TuningStyle: Codable, Hashable, Sendable {
    public static let weightRange = 0.0...10

    public var name: String
    public var weights: [TuningInterval: Double]

    public init(name: String, weights: [TuningInterval: Double]) {
        self.name = name
        self.weights = weights
    }

    public static let balanced = TuningStyle(name: "Balanced", weights: [
        .octave2: 10, .octave4: 10, .octave6: 10, .twelfth3: 10, .doubleOctave4: 7, .fifth3: 3, .fourth4: 3,
    ])
    public static let pureOctaves = TuningStyle(name: "Pure octaves", weights: [.octave2: 10, .octave4: 10, .octave6: 10])
    public static let pureFifths = TuningStyle(name: "Pure fifths", weights: [.fifth3: 10])
    public static let pureTwelfths = TuningStyle(name: "Pure twelfths", weights: [.twelfth3: 10])
    public static let pureNineteenths = TuningStyle(name: "Pure nineteenths", weights: [.nineteenth6: 10])
    public static let presets = [balanced, pureOctaves, pureFifths, pureTwelfths, pureNineteenths]

    /// At least one interval has to count, or there is nothing to tune by.
    public var isUsable: Bool {
        weights.values.allSatisfy(Self.weightRange.contains) && weights.values.contains { $0 > 0 }
    }
}
