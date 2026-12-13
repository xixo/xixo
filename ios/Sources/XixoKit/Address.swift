import Foundation

public struct XixoID: Equatable, Sendable {
    public let origin: URL
    public let username: String?

    public init(origin: URL, username: String?) {
        self.origin = origin
        self.username = username
    }
}

public enum Address {
    public static let hosted = URL(string: "https://xixo.network")!

    public static func id(from typed: String) throws -> XixoID {
        var text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { throw XixoError.invalidAddress(typed) }

        if let bare = username(in: text, bare: true) {
            return XixoID(origin: hosted, username: bare)
        }

        let origin = try origin(from: text)
        if !text.contains("://") { text = "https://" + text }
        let segments = URLComponents(string: text)?.path.split(separator: "/").map(String.init) ?? []
        guard segments.count <= 1 else { throw XixoError.invalidAddress(typed) }
        guard let segment = segments.first else { return XixoID(origin: origin, username: nil) }
        guard let named = username(in: segment, bare: false) else { throw XixoError.invalidAddress(typed) }

        return XixoID(origin: origin, username: named)
    }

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

    private static func username(in text: String, bare: Bool) -> String? {
        var name = Substring(text)
        if name.hasPrefix("+") || name.hasPrefix("@") { name = name.dropFirst() }
        guard !name.isEmpty, name.count <= 64, name.allSatisfy({ $0.isLetter || $0.isNumber || "._-".contains($0) }) else { return nil }
        if bare, name.contains(".") { return nil }

        return String(name)
    }
}
