import Foundation
import Observation
import TuningEngine

/// The person's own styles and temperaments, remembered on this Mac for every piano.
@MainActor @Observable
final class Library {
    static let shared = Library()

    var styles: [TuningStyle] { didSet { save(styles, "customStyles") } }
    var temperaments: [Temperament] { didSet { save(temperaments, "customTemperaments") } }

    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func load<T: Decodable>(_ key: String) -> [T] {
            defaults.data(forKey: key).flatMap { try? JSONDecoder().decode([T].self, from: $0) } ?? []
        }
        styles = load("customStyles")
        temperaments = load("customTemperaments")
    }

    private func save(_ list: some Encodable, _ key: String) {
        if let data = try? JSONEncoder().encode(list) { defaults.set(data, forKey: key) }
    }

    /// Replaces the one with the same name, if there is one.
    func add(_ style: TuningStyle) { styles = styles.filter { $0.name != style.name } + [style] }
    func add(_ temperament: Temperament) {
        temperaments = temperaments.filter { $0.name != temperament.name } + [temperament]
    }
}
