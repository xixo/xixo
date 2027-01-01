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

    public static let listingScopes = ["openid", "profile", "email", "memberships"]

    public struct Service: Codable, Sendable, Equatable {
        public let origin: URL
        public let username: String?
        public let issuer: URL
        public let resource: URL?
        public let scopes: [String]
        let tenantOrigin: String
        public var founding: String? = nil
        var foundingEndpoint: URL? = nil

        public var founds: Bool { foundingEndpoint != nil && founding != nil && founding != "off" }
        public var asksForCode: Bool { founding == "invite" }

        public func address(of place: Place) -> String {
            tenantOrigin.replacingOccurrences(of: "{tenant}", with: place.key)
        }
    }

    public struct Place: Codable, Sendable, Equatable, Identifiable {
        public let key: String
        public let name: String

        public var id: String { key }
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

    public func service(address: String) async -> Service? {
        guard let id = try? Address.id(from: address), let host = id.origin.host(), let scheme = id.origin.scheme,
              let told: Told = try? await transport.json(.json(id.origin.appending(path: ".well-known/xixo"), method: "GET"))
        else { return nil }

        let port = id.origin.port.map { ":\($0)" } ?? ""
        guard told.tenantOrigin == "\(scheme)://{tenant}.\(host)\(port)" else { return nil }

        let front = told.resource.flatMap { Self.sameOrigin($0, id.origin) ? $0 : nil }
        let offered = (told.scopesSupported ?? []).filter { $0 != Self.administratorScope }
        let wanted = Discovery.identityScopes + Self.listingScopes + offered + Self.settingsScopes

        return Service(origin: id.origin, username: id.username, issuer: told.issuer, resource: offered.isEmpty ? nil : front,
                       scopes: wanted.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }, tenantOrigin: told.tenantOrigin,
                       founding: told.founding, foundingEndpoint: told.foundingEndpoint.flatMap { Self.sameOrigin($0, id.origin) ? $0 : nil })
    }

    public func places(in service: Service, accessToken: String) async throws -> [Place] {
        let issuer = try await Discovery(transport: transport).issuer(service.issuer)
        guard let endpoint = issuer.userinfoEndpoint else { throw MasksError.issuerUnreachable(service.issuer) }

        var request = URLRequest.json(endpoint, method: "GET")
        request.setValue("Bearer \(accessToken)", forHTTPHeaderField: "Authorization")
        let listed: Listed = try await transport.json(request)

        return await served(listed.orgs ?? [], in: service)
    }

    public func places(in service: Service, session: Session) async throws -> [Place] {
        let issuer = try await Discovery(transport: transport).issuer(service.issuer)
        guard let endpoint = issuer.userinfoEndpoint else { throw MasksError.issuerUnreachable(service.issuer) }

        let listed: Listed = try await transport.json(try await session.signed(.json(endpoint, method: "GET")))

        return await served(listed.orgs ?? [], in: service)
    }

    public func invitations(in service: Service, session: Session) async throws -> [Place] {
        let issuer = try await Discovery(transport: transport).issuer(service.issuer)
        guard let endpoint = issuer.userinfoEndpoint else { throw MasksError.issuerUnreachable(service.issuer) }

        let listed: Listed = try await transport.json(try await session.signed(.json(endpoint, method: "GET")))

        return listed.orgInvitations ?? []
    }

    public func found(name: String, code: String?, in service: Service, session: Session) async throws -> Place {
        guard let endpoint = service.foundingEndpoint else { throw XixoError.foundingRefused(Self.notCreated) }

        let body = try JSONSerialization.data(withJSONObject: ["name": name, "code": code ?? ""])
        let (data, response) = try await transport.send(try await session.signed(.json(endpoint, method: "POST", body: body)))
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase

        guard response.statusCode == 201, let place = try? decoder.decode(Place.self, from: data) else {
            throw XixoError.foundingRefused((try? decoder.decode(FoundingRefusal.self, from: data))?.errorDescription ?? Self.notCreated)
        }

        return place
    }

    static let notCreated = "The xixo was not created. Try again in a minute."

    func served(_ places: [Place], in service: Service) async -> [Place] {
        let discovery = Discovery(transport: transport)

        return await withTaskGroup(of: Place?.self) { group in
            for place in places {
                group.addTask {
                    guard let origin = try? Address.origin(from: service.address(of: place)),
                          (try? await discovery.resource(at: origin)) != nil
                    else { return nil }

                    return place
                }
            }

            var answering: Set<String> = []
            for await place in group { if let place { answering.insert(place.key) } }

            return places.filter { answering.contains($0.key) }
        }
    }

    static func offersPasses(at origin: URL, transport: Transport) async throws -> Bool {
        let found: Offered = try await transport.json(.json(origin.appending(path: ".well-known/oauth-protected-resource"), method: "GET"))
        guard let endpoint = found.passEndpoint else { return false }
        return sameOrigin(endpoint, origin)
    }

    static func sameOrigin(_ one: URL, _ other: URL) -> Bool {
        let port = { (url: URL) in url.port ?? (url.scheme?.lowercased() == "http" ? 80 : 443) }
        return one.scheme?.lowercased() == other.scheme?.lowercased() && one.host()?.lowercased() == other.host()?.lowercased() && port(one) == port(other)
    }

    static func scopes(for resource: ResourceMetadata) -> [String] {
        let offered = Discovery.scopes(for: resource).filter { $0 != administratorScope }
        return offered + settingsScopes.filter { !offered.contains($0) }
    }
}

struct Told: Decodable {
    let issuer: URL
    let tenantOrigin: String
    let resource: URL?
    let scopesSupported: [String]?
    let founding: String?
    let foundingEndpoint: URL?
}

struct FoundingRefusal: Decodable {
    let errorDescription: String?
}

struct Listed: Decodable {
    let orgs: [SignIn.Place]?
    let orgInvitations: [SignIn.Place]?
}

struct Offered: Decodable {
    let passEndpoint: URL?
}

public struct Opening: Sendable, Equatable {
    public let authorization: String
    public let endsAt: Date

    public var ended: Bool { endsAt <= .now }
}

struct Pass: Decodable {
    let authorization: String
}
