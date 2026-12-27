import Foundation

public enum TuningStyle: String, Codable, CaseIterable, Sendable {
    case balanced, cleanOctaves, pureTwelfths
}

public enum Temperament: String, Codable, CaseIterable, Sendable {
    case equal, werckmeister3, kirnberger3, vallotti

    /// Cents from equal temperament, starting at C.
    private var fromC: [Double] {
        switch self {
        case .equal: Array(repeating: 0, count: 12)
        case .werckmeister3: [0, -9.8, -7.8, -5.9, -9.8, -2, -11.7, -3.9, -7.8, -11.7, -3.9, -7.8]
        case .kirnberger3: [0, -9.8, -6.8, -5.9, -13.7, -2, -9.8, -3.4, -7.8, -10.3, -3.9, -11.7]
        case .vallotti: [0, -5.9, -3.9, -2, -7.8, 2, -7.8, -2, -3.9, -5.9, 0, -9.8]
        }
    }

    /// Cents from equal temperament, shifted so A is always 0.
    public func offset(key: Int) -> Double {
        fromC[(key + 9) % 12] - fromC[9]
    }
}

/// Key 0 is A0, key 87 is C8.
public func noteName(_ key: Int) -> String {
    let names = ["A", "A♯", "B", "C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯"]
    return names[key % 12] + String((key + 9) / 12)
}
