import Foundation
import Masks

public struct SignIn: Sendable {
    public static let scheme = "xixo"
    public static let redirectURI = URL(string: "xixo://oauth/callback")!
    public static let administratorScope = "xixo:settings:admin"
    public static let settingsScopes = ["xixo:settings:read", "xixo:settings:write"]

    public struct Found: Sendable, Equatable {
        public let origin: URL
        public let username: String?
        public let resource: ResourceMetadata
        public let offersPasses: Bool

        public var issuer: URL { resource.authorizationServers[0] }
        public var scopes: [String] { SignIn.scopes(for: resource) }
    }

    let transport: Transport

    public init(transport: Transport = URLSessionTransport()) {
        self.transport = transport
    }

    public func find(address: String) async throws -> Found {
        let id = try Address.id(from: address)
        let resource: ResourceMetadata

        do {
            resource = try await Discovery(transport: transport).resource(at: id.origin)
        } catch MasksError.resourceUnreachable {
            throw XixoError.notXixo(id.origin)
        }

        return Found(origin: id.origin, username: id.username, resource: resource,
                     offersPasses: try await Self.offersPasses(at: id.origin, transport: transport))
    }

    static func offersPasses(at origin: URL, transport: Transport) async throws -> Bool {
        let found: Offered = try await transport.json(.json(origin.appending(path: ".well-known/oauth-protected-resource"), method: "GET"))
        return found.passEndpoint != nil
    }

    static func scopes(for resource: ResourceMetadata) -> [String] {
        let offered = Discovery.scopes(for: resource).filter { $0 != administratorScope }
        return offered + settingsScopes.filter { !offered.contains($0) }
    }
}

struct Offered: Decodable {
    let passEndpoint: URL?
}

struct Pass: Decodable {
    let authorization: String
}
