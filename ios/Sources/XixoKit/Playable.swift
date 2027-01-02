import Foundation
import Masks

public struct Playable: Sendable, Equatable {
    public let url: URL
    public let headers: [String: String]
    public let endsAt: Date

    public var ended: Bool { endsAt <= .now }

    public var options: [String: Any]? {
        headers.isEmpty ? nil : ["AVURLAssetHTTPHeaderFieldsKey": headers]
    }
}

extension Connection {
    public func playable(_ path: String) async throws -> Playable {
        if let found = await located(path) { return found }

        let opened = try await opening(for: "GET", path)

        return Playable(url: url(at: path), headers: ["Authorization": opened.authorization], endsAt: opened.endsAt)
    }

    public func castable(_ path: String, at size: VideoSize = .auto) async throws -> Playable {
        guard let link = try await run(Operations.castLinks, .init(paths: [path])).castLinks.first else {
            throw XixoError.graphQL(["xixo could not make a link to play this."])
        }

        return Playable(url: url(at: link.url(at: size)), headers: [:], endsAt: Date.now.addingTimeInterval(Self.castLasts))
    }

    private static let castLasts: TimeInterval = 5 * 60 * 60

    func located(_ path: String) async -> Playable? {
        let parts = path.split(separator: "/")
        guard parts.count == 3, parts[0] == "references", parts[2] == "content", parts[1].allSatisfy(\.isNumber),
              let (body, response) = try? await send("/references/\(parts[1])/address"), response.statusCode == 200,
              let found = try? Self.addresses.decode(Address.self, from: body), let url = found.url, let endsAt = found.expiresAt
        else { return nil }

        return Playable(url: url, headers: [:], endsAt: endsAt.addingTimeInterval(-300))
    }

    private static let addresses: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        return decoder
    }()

    private struct Address: Decodable {
        let url: URL?
        let expiresAt: Date?
    }
}
