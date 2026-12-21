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

    public static let followers: Set<String> = [
        "fbclid", "gclid", "gclsrc", "dclid", "gbraid", "wbraid", "msclkid", "twclid", "ttclid", "igshid", "yclid",
        "mc_cid", "mc_eid", "_hsenc", "_hsmi", "mkt_tok", "oly_anon_id", "oly_enc_id", "vero_id", "s_cid",
    ]

    public static func cleaned(_ url: URL) -> URL {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false), let asked = parts.percentEncodedQueryItems else { return url }

        let kept = asked.filter { item in
            let name = item.name.lowercased()
            return !followers.contains(name) && !name.hasPrefix("utm_")
        }
        guard kept.count != asked.count else { return url }

        parts.percentEncodedQueryItems = kept.isEmpty ? nil : kept
        return parts.url ?? url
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
