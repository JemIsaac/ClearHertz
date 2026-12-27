import Foundation

/// The instrument and who owns it. All optional, free text.
public struct PianoDetails: Codable, Equatable, Sendable {
    public var maker = ""
    public var model = ""
    public var serial = ""
    public var year = ""
    public var location = ""
    public var customer = ""
    public var phone = ""
    public var email = ""
    public var address = ""
    public var notes = ""

    public init() {}
}

/// One visit: how each key was found, and how it was left. In cents from the target.
public struct TuningRecord: Codable, Equatable, Identifiable, Sendable {
    public var id = UUID()
    public var date: Date
    public var a4: Double
    public var style: String
    public var temperament: String
    public var isPitchRaise = false
    public var found: [Int: Double] = [:]
    public var left: [Int: Double] = [:]
    public var notes = ""

    public init(date: Date, piano: Piano, isPitchRaise: Bool = false) {
        // Files keep whole seconds.
        self.date = Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down))
        a4 = piano.a4
        style = piano.style.name
        temperament = piano.temperament.name
        self.isPitchRaise = isPitchRaise
    }
}
