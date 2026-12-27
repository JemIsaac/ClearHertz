import Foundation

public enum PianoFileError: LocalizedError, Equatable {
    case notAPianoFile, newerVersion(Int), badValue(String)

    public var errorDescription: String? {
        switch self {
        case .notAPianoFile: "This is not a ClearHertz piano file."
        case .newerVersion: "This piano file was made by a newer version of ClearHertz. Update the app to open it."
        case .badValue(let what): "This piano file has a value that cannot be right: \(what)."
        }
    }
}

public struct Piano: Codable, Equatable, Sendable {
    public static let a4Range = 400.0...480
    public static let stiffnessRange = 0.00001...0.02
    public static let stretchRange = -20.0...30
    /// How far in the ends of the keyboard may be. A4 is always there to tune from.
    public static let lowestKeys = 0...24
    public static let highestKeys = 60...87
    static let fileVersion = 2

    public var name = ""
    public var a4 = 440.0
    /// The ends of the keyboard. Many older pianos have 85 keys and stop at A7, which is key 84.
    public var lowestKey = 0
    public var highestKey = 87
    public var style = TuningStyle.balanced
    public var temperament = Temperament.equal
    /// The note the temperament starts on. 0 is C.
    public var temperamentRoot = 0
    /// Extra cents flat at A0 and sharp at C8, on top of the style.
    public var bassStretch = 0.0
    public var trebleStretch = 0.0
    public var overpull = Overpull()
    /// Measured stiffness by key.
    public var stiffness: [Int: Double] = [:]
    /// Measured strength of partials 1 to 10 by key, in dB below the loudest.
    public var partialLevels: [Int: [Double]] = [:]
    public var details = PianoDetails()
    /// Newest first.
    public var history: [TuningRecord] = []

    public init() {}

    public var keys: ClosedRange<Int> { lowestKey...highestKey }

    public static func clampA4(_ value: Double) -> Double {
        value.isNaN ? 440 : min(max(value, a4Range.lowerBound), a4Range.upperBound)
    }

    /// True if both would give the same tuning, whatever their records say.
    public func hasSameTuning(as other: Piano) -> Bool {
        a4 == other.a4 && style == other.style && temperament == other.temperament
            && temperamentRoot == other.temperamentRoot && bassStretch == other.bassStretch
            && trebleStretch == other.trebleStretch && stiffness == other.stiffness
            && partialLevels == other.partialLevels && keys == other.keys
    }

    // MARK: Files

    private struct Version: Codable { var version: Int }

    /// Version 1 files, from the first beta.
    private struct FirstFile: Decodable {
        var name: String
        var a4: Double
        var style: String
        var temperament: String
        var stiffness: [Int: Double]
    }

    public init(data: Data) throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // Read the version alone first: a newer file may not match today's layout.
        guard let version = try? decoder.decode(Version.self, from: data).version, version >= 1 else {
            throw PianoFileError.notAPianoFile
        }
        guard version <= Self.fileVersion else { throw PianoFileError.newerVersion(version) }
        if version == 1 {
            let styles = ["balanced": TuningStyle.balanced, "cleanOctaves": .pureOctaves, "pureTwelfths": .pureTwelfths]
            let temperaments = ["equal": Temperament.equal, "werckmeister3": .werckmeister3,
                                "kirnberger3": .kirnberger3, "vallotti": .vallotti]
            guard let file = try? decoder.decode(FirstFile.self, from: data),
                  let style = styles[file.style], let temperament = temperaments[file.temperament] else {
                throw PianoFileError.notAPianoFile
            }
            name = file.name
            a4 = file.a4
            self.style = style
            self.temperament = temperament
            stiffness = file.stiffness
        } else {
            guard let piano = try? decoder.decode(Piano.self, from: data) else { throw PianoFileError.notAPianoFile }
            self = piano
        }
        try check()
    }

    private struct PrototypeFile: Decodable {
        var name: String?
        var a4: Double
        var stiffness: [Int: Double]

        enum Keys: String, CodingKey { case name, a4, B }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: Keys.self)
            name = try values.decodeIfPresent(String.self, forKey: .name)
            stiffness = try values.decode([Int: Double].self, forKey: .B)
            if let text = try? values.decode(String.self, forKey: .a4) {
                a4 = Double(text) ?? .nan
            } else {
                a4 = try values.decode(Double.self, forKey: .a4)
            }
        }
    }

    /// Reads a file exported by the web prototype.
    public init(prototypeData: Data) throws {
        guard let file = try? JSONDecoder().decode(PrototypeFile.self, from: prototypeData) else {
            throw PianoFileError.notAPianoFile
        }
        name = file.name ?? ""
        a4 = file.a4
        stiffness = file.stiffness
        try check()
    }

    private func check() throws {
        func require(_ isFine: Bool, _ what: @autoclosure () -> String) throws {
            if !isFine { throw PianoFileError.badValue(what()) }
        }
        let keys = 0..<88
        try require(Self.lowestKeys.contains(lowestKey) && Self.highestKeys.contains(highestKey), "number of keys")
        try require(Self.a4Range.contains(a4), "A4 is \(a4) Hz")
        for (key, value) in stiffness {
            try require(keys.contains(key), "key number \(key)")
            try require(Self.stiffnessRange.contains(value), "string stiffness \(value) for \(noteName(key))")
        }
        for (key, levels) in partialLevels {
            try require(keys.contains(key) && levels.count <= 10 && levels.allSatisfy { (-200...0).contains($0) },
                        "overtone strengths for key number \(key)")
        }
        try require(style.isUsable, "tuning style \(style.name)")
        try require(temperament.isUsable && (0..<12).contains(temperamentRoot), "temperament \(temperament.name)")
        try require(Self.stretchRange.contains(bassStretch) && Self.stretchRange.contains(trebleStretch), "extra stretch")
        try require([overpull.bass, overpull.tenor, overpull.treble].allSatisfy(Overpull.range.contains), "overpull")
        for record in history {
            for (key, cents) in record.found.map({ ($0, $1) }) + record.left.map({ ($0, $1) }) {
                try require(keys.contains(key) && abs(cents) <= 1200, "a history reading for key number \(key)")
            }
        }
    }

    private struct File: Encodable {
        let piano: Piano

        func encode(to encoder: Encoder) throws {
            try Version(version: Piano.fileVersion).encode(to: encoder)
            try piano.encode(to: encoder)
        }
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(File(piano: self))
    }
}
