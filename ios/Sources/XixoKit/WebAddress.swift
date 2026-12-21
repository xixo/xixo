import Foundation

public enum WebAddress {
    public static let search = "https://duckduckgo.com/"

    public static func url(for typed: String) -> URL? {
        let said = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !said.isEmpty else { return nil }

        if let given = URL(string: said), let scheme = given.scheme?.lowercased(), ["http", "https"].contains(scheme), given.host() != nil {
            return given
        }
        if names(said), let guessed = URL(string: "https://\(said)"), guessed.host() != nil { return guessed }

        var asked = URLComponents(string: search)
        asked?.queryItems = [URLQueryItem(name: "q", value: said)]
        return asked?.url
    }

    public static func shown(_ url: URL?) -> String {
        guard let host = url?.host() else { return "" }

        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }

    private static func names(_ said: String) -> Bool {
        guard !said.contains(where: \.isWhitespace), !said.contains("://") else { return false }
        let host = said.split(separator: "/", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? said
        let name = host.split(separator: ":").first.map(String.init) ?? host

        return name == "localhost" || (name.contains(".") && !name.hasPrefix(".") && !name.hasSuffix("."))
    }
}
