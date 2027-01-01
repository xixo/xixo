import Foundation
import Masks

public struct Site: Codable, Sendable, Equatable {
    public var origin: URL
    public var service: SignIn.Service?
    public var places: [SignIn.Place]?

    public init(origin: URL, service: SignIn.Service? = nil, places: [SignIn.Place]? = nil) {
        self.origin = origin
        self.service = service
        self.places = places
    }

    public var place: SignIn.Place? {
        guard let service else { return nil }
        return places?.first { (try? Address.origin(from: service.address(of: $0))) == origin }
    }

    public var others: [SignIn.Place] {
        let here = place
        return (places ?? []).filter { $0 != here }
    }
}

public struct Vaults: Sendable {
    public static let service = "network.xixo.app"

    public let masks: Vault
    public let origin: Vault
    public let roster: Vault
    public let parked: @Sendable (String) -> Vault

    public init(masks: Vault, origin: Vault, roster: Vault, parked: @escaping @Sendable (String) -> Vault) {
        self.masks = masks
        self.origin = origin
        self.roster = roster
        self.parked = parked
    }

    public static let keychain = Vaults(masks: Keychain(service: service, account: "masks"),
                                        origin: Keychain(service: service, account: "origin"),
                                        roster: Keychain(service: service, account: "roster")) { Keychain(service: service, account: $0) }

    public static func memory() -> Vaults {
        let slots = Slots()
        return Vaults(masks: MemoryVault(), origin: MemoryVault(), roster: MemoryVault()) { slots.vault($0) }
    }

    public func erase() {
        try? masks.erase()
        try? origin.erase()
    }
}

final class Slots: @unchecked Sendable {
    private let lock = NSLock()
    private var vaults: [String: Vault] = [:]

    func vault(_ name: String) -> Vault {
        lock.withLock {
            if let vault = vaults[name] { return vault }
            let vault = MemoryVault()
            vaults[name] = vault
            return vault
        }
    }
}

public actor Connection {
    public nonisolated let origin: URL
    public let session: Masks.Session

    let vaults: Vaults

    public init(origin: URL, session: Masks.Session, vaults: Vaults = .keychain) {
        self.origin = origin
        self.session = session
        self.vaults = vaults
    }

    public static func restore(transport: Transport = URLSessionTransport(), vaults: Vaults = .keychain) -> Connection? {
        guard let site = site(in: vaults), let session = Masks.Session.restore(transport: transport, vault: vaults.masks)
        else {
            vaults.erase()
            return nil
        }

        return Connection(origin: site.origin, session: session, vaults: vaults)
    }

    public static func site(in vaults: Vaults) -> Site? {
        (try? vaults.origin.read()).flatMap { try? Masks.JSON.decoder.decode(Site.self, from: $0) }
    }

    public static func open(_ found: SignIn.Found, session: Masks.Session, vaults: Vaults = .keychain,
                            service: SignIn.Service? = nil, places: [SignIn.Place]? = nil) throws -> Connection {
        try vaults.origin.write(try Masks.JSON.encoder.encode(Site(origin: found.origin, service: service, places: places)))

        return Connection(origin: found.origin, session: session, vaults: vaults)
    }

    public func protect(transport: Transport = URLSessionTransport()) async {
        guard await !session.isDPoP, (try? await SignIn.offersPasses(at: origin, transport: transport)) == true else { return }

        try? await session.adoptDPoP()
    }

    public func account() async -> Account {
        _ = await session.introduce()
        return await session.account
    }

    public func send(_ path: String, method: String = "GET", body: Data? = nil, contentType: String? = nil,
                     accept: String = "application/json", within: TimeInterval? = nil) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url(at: path))
        if let within { request.timeoutInterval = within }
        request.httpMethod = method
        request.httpBody = body
        request.setValue(accept, forHTTPHeaderField: "Accept")
        if let contentType { request.setValue(contentType, forHTTPHeaderField: "Content-Type") }

        do {
            return try await session.send(request)
        } catch MasksError.signedOut {
            vaults.erase()
            throw MasksError.signedOut
        }
    }

    nonisolated public func url(at path: String) -> URL {
        let parts = path.trimmingPrefix("/").split(separator: "?", maxSplits: 1)
        let page = origin.appending(path: parts.first ?? "")
        guard parts.count == 2, var components = URLComponents(url: page, resolvingAgainstBaseURL: false) else { return page }

        components.query = String(parts[1])
        return components.url ?? page
    }

    public func authorization(for method: String, _ path: String) async throws -> String {
        try await opening(for: method, path).authorization
    }

    public func opening(for method: String, _ path: String) async throws -> Opening {
        let token = try await session.accessToken()
        let endsAt = await session.account.tokens.expiresAt
        guard await session.isDPoP else { return Opening(authorization: "Bearer \(token)", endsAt: endsAt) }

        let opened = "/" + path.trimmingPrefix("/").prefix { $0 != "?" }
        let body = try JSONSerialization.data(withJSONObject: ["method": method, "path": opened])
        let (data, response) = try await send("/passes", method: "POST", body: body, contentType: "application/json")

        return Opening(authorization: try answer(Pass.self, data, response).authorization, endsAt: endsAt)
    }

    public func data(at path: String, within: TimeInterval? = nil) async throws -> Data {
        let (data, response) = try await send(path, accept: "*/*", within: within)

        guard (200..<300).contains(response.statusCode) else {
            throw XixoError.unexpectedStatus(response.statusCode, String(decoding: data.prefix(200), as: UTF8.self))
        }

        return data
    }

    public func signedIn(at path: String) async -> URL {
        var items = [URLQueryItem(name: "return_to", value: "/" + path.trimmingPrefix("/"))]
        if let token = try? await session.transferSession() {
            items.append(URLQueryItem(name: "session_transfer_token", value: token))
        }

        var components = URLComponents(url: origin.appending(path: "auth"), resolvingAgainstBaseURL: false)!
        components.queryItems = items
        return components.url!
    }
}
