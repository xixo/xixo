import Foundation

enum RecentSearches {
    static let most = 8
    static let key = "searched"

    static func load() -> [String] {
        UserDefaults.standard.stringArray(forKey: key) ?? []
    }

    static func add(_ query: String) -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return load() }

        let kept = Array(([trimmed] + load().filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }).prefix(most))
        UserDefaults.standard.set(kept, forKey: key)
        return kept
    }

    static func forget() {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
