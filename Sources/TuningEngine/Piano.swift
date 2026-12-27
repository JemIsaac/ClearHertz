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

public struct Piano: Equatable, Sendable {
    public static let a4Range = 400.0...480
    public static let stiffnessRange = 0.00001...0.02

    public var name = ""
    public var a4 = 440.0
    public var style = TuningStyle.balanced
    public var temperament = Temperament.equal
    /// Measured stiffness by key.
    public var stiffness: [Int: Double] = [:]

    public init() {}

    public static func clampA4(_ value: Double) -> Double {
        value.isNaN ? 440 : min(max(value, a4Range.lowerBound), a4Range.upperBound)
    }

    private struct File: Codable {
        var version: Int
        var name: String
        var a4: Double
        var style: TuningStyle
        var temperament: Temperament
        var stiffness: [Int: Double]
    }

    private struct Version: Decodable { var version: Int }

    public init(data: Data) throws {
        // Read the version alone first: a newer file may not match today's layout.
        guard let version = try? JSONDecoder().decode(Version.self, from: data).version, version >= 1 else {
            throw PianoFileError.notAPianoFile
        }
        guard version == 1 else { throw PianoFileError.newerVersion(version) }
        guard let file = try? JSONDecoder().decode(File.self, from: data) else { throw PianoFileError.notAPianoFile }
        name = file.name
        a4 = file.a4
        style = file.style
        temperament = file.temperament
        stiffness = file.stiffness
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
        guard Self.a4Range.contains(a4) else { throw PianoFileError.badValue("A4 is \(a4) Hz") }
        for (key, value) in stiffness {
            guard (0..<88).contains(key) else { throw PianoFileError.badValue("key number \(key)") }
            guard Self.stiffnessRange.contains(value) else {
                throw PianoFileError.badValue("string stiffness \(value) for \(noteName(key))")
            }
        }
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(File(version: 1, name: name, a4: a4, style: style,
                                       temperament: temperament, stiffness: stiffness))
    }
}
