import Foundation
import Masks

public struct SignIn: Sendable {
    public static let scheme = "xixo"
    public static let redirectURI = URL(string: "xixo://oauth/callback")!
    public static let administratorScope = "xixo:settings:admin"
    public static let settingsScopes = ["xixo:settings:read", "xixo:settings:write"]

    public struct Pending: Sendable, Equatable {
        public let origin: URL
        public let resource: ResourceMetadata
        public let authorization: Authorization.Pending

        public var url: URL { authorization.url }
    }

    let transport: Transport
    let vaults: Vaults

    public init(transport: Transport = URLSessionTransport(), vaults: Vaults = .keychain) {
        self.transport = transport
        self.vaults = vaults
    }

    public func begin(address: String, clientName: String, approvals: Bool = false) async throws -> Pending {
        let id = try Address.id(from: address)
        let origin = id.origin
        let resource: ResourceMetadata

        do {
            resource = try await Discovery(transport: transport).resource(at: origin)
        } catch MasksError.resourceUnreachable {
            throw XixoError.notXixo(origin)
        }

        let pending = try await authorization.connect(issuer: resource.authorizationServers[0], clientName: clientName,
                                                      redirectURI: Self.redirectURI, scopes: Self.scopes(for: resource),
                                                      resource: resource.resource, loginHint: id.username, approvals: approvals)

        return Pending(origin: origin, resource: resource, authorization: pending)
    }

    static func scopes(for resource: ResourceMetadata) -> [String] {
        let offered = Discovery.scopes(for: resource).filter { $0 != administratorScope }
        return offered + settingsScopes.filter { !offered.contains($0) }
    }

    public func finish(_ pending: Pending, callback: URL) async throws -> Connection {
        let account = try await authorization.finish(pending.authorization, callback: callback)
        try vaults.origin.write(try Masks.JSON.encoder.encode(Site(origin: pending.origin)))

        return Connection(origin: pending.origin, session: Masks.Session(account: account, transport: transport, vault: vaults.masks), vaults: vaults)
    }

    public func abandon(_ pending: Pending) async {
        await authorization.abandon(pending.authorization)
    }

    private var authorization: Authorization {
        Authorization(transport: transport, vault: vaults.masks)
    }
}
