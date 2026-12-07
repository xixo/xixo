import Foundation
import XixoKit

enum CatalogCache {
    struct Saved: Codable {
        let origin: URL
        let rows: [Row]
        let total: Int
    }

    static let limit = 60

    static var file: URL {
        URL.applicationSupportDirectory.appending(path: "catalog.json")
    }

    static func saved(for origin: URL) -> Saved? {
        guard let data = try? Data(contentsOf: file),
              let saved = try? decoder.decode(Saved.self, from: data),
              saved.origin == origin else { return nil }

        return saved
    }

    static func save(_ rows: [Row], total: Int, origin: URL) {
        guard let data = try? encoder.encode(Saved(origin: origin, rows: Array(rows.prefix(limit)), total: total)) else { return }

        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        #if os(iOS)
        try? data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try? data.write(to: file, options: .atomic)
        #endif
    }

    static func forget() {
        try? FileManager.default.removeItem(at: file)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }

    private static var decoder: JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
