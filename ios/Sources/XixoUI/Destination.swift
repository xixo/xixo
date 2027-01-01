import Foundation

struct Destination: Codable, Equatable {
    let origin: URL
    let id: String
    let name: String

    static let key = "destination"

    static func key(for origin: URL) -> String { "\(key) \(origin.absoluteString)" }

    static func current(for origin: URL) -> Destination? {
        let kept = UserDefaults.standard.data(forKey: key(for: origin)) ?? UserDefaults.standard.data(forKey: key)
        guard let kept, let held = try? JSONDecoder().decode(Destination.self, from: kept), held.origin == origin else { return nil }

        return held
    }

    static func set(_ destination: Destination?, for origin: URL) {
        UserDefaults.standard.set(destination.flatMap { try? JSONEncoder().encode($0) }, forKey: key(for: origin))
        if let data = UserDefaults.standard.data(forKey: key), (try? JSONDecoder().decode(Destination.self, from: data))?.origin == origin {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }
}
