import Foundation

struct Destination: Codable, Equatable {
    let origin: URL
    let id: String
    let name: String

    static let key = "destination"

    static func current(for origin: URL) -> Destination? {
        guard let data = UserDefaults.standard.data(forKey: key),
              let held = try? JSONDecoder().decode(Destination.self, from: data),
              held.origin == origin else { return nil }

        return held
    }

    static func set(_ destination: Destination?) {
        UserDefaults.standard.set(destination.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }
}
