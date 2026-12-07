import Foundation

public enum Address {
    public static func origin(from typed: String) throws -> URL {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !text.isEmpty else { throw XixoError.invalidAddress(typed) }

        if !text.contains("://") { text = "https://" + text }

        guard var components = URLComponents(string: text),
              let scheme = components.scheme?.lowercased(), ["http", "https"].contains(scheme),
              let host = components.host, !host.isEmpty, !host.contains(" ")
        else { throw XixoError.invalidAddress(typed) }

        components.scheme = scheme
        components.path = ""
        components.query = nil
        components.fragment = nil
        components.user = nil
        components.password = nil

        guard let url = components.url else { throw XixoError.invalidAddress(typed) }

        return url
    }

    public static func display(_ origin: URL) -> String {
        guard let host = origin.host else { return origin.absoluteString }

        if let port = origin.port { return "\(host):\(port)" }

        return host
    }
}
