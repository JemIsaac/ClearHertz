import Foundation

public struct Temperament: Codable, Hashable, Sendable {
    public static let offsetRange = -50.0...50

    public var name: String
    /// Cents from equal temperament for C, C♯, D and so on.
    public var offsets: [Double]

    public init(name: String, offsets: [Double]) {
        self.name = name
        self.offsets = offsets
    }

    /// Cents from equal temperament, shifted so A is always 0.
    /// `root` moves the whole pattern: 0 starts it on C, 2 on D.
    public func offset(key: Int, root: Int = 0) -> Double {
        func value(_ note: Int) -> Double { offsets[(note - root + 12) % 12] }
        return value((key + 9) % 12) - value(9)
    }

    public var isUsable: Bool { offsets.count == 12 && offsets.allSatisfy(Self.offsetRange.contains) }

    // MARK: Presets

    /// The gap between twelve pure fifths and seven octaves.
    static let pythagoreanComma = 1200 * log2(531_441.0 / 524_288)
    /// The gap between four pure fifths and a pure major third.
    static let syntonicComma = 1200 * log2(81.0 / 80)
    static let schisma = pythagoreanComma - syntonicComma

    /// Builds a temperament from how far each fifth is from pure, in the order
    /// C–G, G–D, D–A, A–E, E–B, B–F♯, F♯–C♯, C♯–G♯, G♯–E♭, E♭–B♭, B♭–F. The last, F–C, is whatever remains.
    init(_ name: String, fifths: [Double]) {
        let pure = 1200 * log2(1.5)
        var offsets = [Double](repeating: 0, count: 12)
        var note = 0
        var cents = 0.0
        for error in fifths {
            note = (note + 7) % 12
            cents += pure + error - 700
            offsets[note] = cents
        }
        self.init(name: name, offsets: offsets)
    }

    /// Eleven equally narrowed fifths, leaving the wide one at G♯–E♭.
    private static func meantone(_ name: String, _ share: Double) -> Temperament {
        let error = -share * syntonicComma
        // F–C is one of the eleven, so G♯–E♭ takes up what is left.
        let wide = -pythagoreanComma - 11 * error
        return Temperament(name, fifths: Array(repeating: error, count: 8) + [wide, error, error])
    }

    /// Fifths narrowed by whole numbers of `1/parts` of the Pythagorean comma.
    private static func divided(_ name: String, _ parts: Double, _ pattern: [Double]) -> Temperament {
        Temperament(name, fifths: pattern.map { $0 * pythagoreanComma / parts })
    }

    /// As above for the syntonic comma, with F♯–C♯ taking the small remainder.
    private static func kirnberger(_ name: String, _ parts: Double, _ pattern: [Double]) -> Temperament {
        var fifths = pattern.map { $0 * syntonicComma / parts }
        fifths[6] = -schisma
        return Temperament(name, fifths: fifths)
    }

    public static let equal = Temperament(name: "Equal", offsets: Array(repeating: 0, count: 12))
    public static let werckmeister3 = divided("Werckmeister III", 4, [-1, -1, -1, 0, 0, -1, 0, 0, 0, 0, 0])
    public static let kirnberger3 = kirnberger("Kirnberger III", 4, [-1, -1, -1, -1, 0, 0, 0, 0, 0, 0, 0])
    public static let vallotti = divided("Vallotti", 6, [-1, -1, -1, -1, -1, 0, 0, 0, 0, 0, 0])

    public static let presets: [Temperament] = [
        equal,
        vallotti,
        Temperament("Young I", fifths: youngFirst),
        divided("Young II", 6, [-1, -1, -1, -1, -1, -1, 0, 0, 0, 0, 0]),
        werckmeister3,
        divided("Werckmeister IV", 3, [-1, 0, -1, 0, -1, 0, -1, 0, 1, 1, -1]),
        divided("Werckmeister V", 4, [0, 0, -1, -1, 0, 0, -1, -1, 1, 0, 0]),
        kirnberger("Kirnberger II", 2, [0, 0, -1, -1, 0, 0, 0, 0, 0, 0, 0]),
        kirnberger3,
        divided("Kellner", 5, [-1, -1, -1, -1, 0, -1, 0, 0, 0, 0, 0]),
        divided("Barnes", 6, [-1, -1, -1, -1, 0, -1, 0, 0, 0, 0, 0]),
        divided("Lehman", 12, [-2, -2, -2, -2, 0, 0, 0, -1, -1, -1, 1]),
        meantone("Meantone 1/3 comma", 1.0 / 3),
        meantone("Meantone 2/7 comma", 2.0 / 7),
        meantone("Meantone 1/4 comma", 1.0 / 4),
        meantone("Meantone 1/5 comma", 1.0 / 5),
        meantone("Meantone 1/6 comma", 1.0 / 6),
        meantone("Meantone 1/8 comma", 1.0 / 8),
        meantone("Pythagorean", 0),
        Temperament(name: "Just intonation", offsets: just),
    ]

    private static let youngFirst: [Double] = {
        let wide = -3 * syntonicComma / 16
        let small = (-pythagoreanComma - 4 * wide) / 4
        return [wide, wide, wide, wide, small, small, 0, 0, 0, 0, small]
    }()

    private static let just: [Double] = {
        let ratios: [(Double, Double)] = [(1, 1), (16, 15), (9, 8), (6, 5), (5, 4), (4, 3), (45, 32), (3, 2), (8, 5), (5, 3), (9, 5), (15, 8)]
        return ratios.enumerated().map { 1200 * log2($1.0 / $1.1) - 100 * Double($0) }
    }()
}

/// Key 0 is A0, key 87 is C8.
public func noteName(_ key: Int) -> String {
    pitchNames[(key + 9) % 12] + String((key + 9) / 12)
}

/// C first, in the order temperaments use.
public let pitchNames = ["C", "C♯", "D", "D♯", "E", "F", "F♯", "G", "G♯", "A", "A♯", "B"]
