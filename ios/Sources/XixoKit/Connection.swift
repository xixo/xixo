import Foundation
import Masks

public struct Site: Codable, Sendable, Equatable {
    public var origin: URL

    public init(origin: URL) {
        self.origin = origin
    }
}

public struct Vaults: Sendable {
    public static let service = "network.xixo.app"

    public let masks: Vault
    public let origin: Vault

    public init(masks: Vault, origin: Vault) {
        self.masks = masks
        self.origin = origin
    }

    public static let keychain = Vaults(masks: Keychain(service: service, account: "masks"),
                                        origin: Keychain(service: service, account: "origin"))

    public static func memory() -> Vaults {
        Vaults(masks: MemoryVault(), origin: MemoryVault())
    }

    func erase() {
        try? masks.erase()
        try? origin.erase()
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
        guard let data = try? vaults.origin.read(), let site = try? Masks.JSON.decoder.decode(Site.self, from: data),
              let session = Masks.Session.restore(transport: transport, vault: vaults.masks)
        else {
            vaults.erase()
            return nil
        }

        return Connection(origin: site.origin, session: session, vaults: vaults)
    }

    public func account() async -> Account {
        _ = await session.introduce()
        return await session.account
    }

    public func send(_ path: String, method: String = "GET", body: Data? = nil, contentType: String? = nil,
                     accept: String = "application/json") async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: url(at: path))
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

    public func bearer() async throws -> String {
        try await session.accessToken()
    }

    public func data(at path: String) async throws -> Data {
        let (data, response) = try await send(path, accept: "*/*")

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

    public func gain(_ scopes: [String], reason: String, approvals: Bool,
                     present: @Sendable (Upgrade) async throws -> URL) async throws {
        if await session.holds(scopes) { return }

        if await session.canApprove {
            do {
                try await session.approve(scopes, reason: reason)
                return
            } catch MasksError.tokenRefused {
            } catch MasksError.approvalUnavailable {
            }
        }

        let upgrade = try await session.beginUpgrade(to: scopes, redirectURI: SignIn.redirectURI, maxAge: approvals ? 600 : nil,
                                                     approvals: approvals)
        try await session.finishUpgrade(upgrade, callback: try await present(upgrade))

        guard await session.holds(scopes) else { throw MasksError.scopesRefused(scopes) }
        if approvals { try? await session.enrollApproval(reason: reason) }
    }

    public func signOut() async {
        await session.signOut()
        vaults.erase()
    }
}
