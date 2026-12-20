import CryptoKit
import Foundation
import Masks
@testable import XixoKit

final class Fake: Transport, @unchecked Sendable {
    typealias Answer = (URLRequest) throws -> (Int, Any)

    private let lock = NSLock()
    private var answers: [String: Answer] = [:]
    private(set) var seen: [URLRequest] = []

    let xixo = URL(string: "https://xixo.example.com")!
    let masks = URL(string: "https://id.example.com")!

    init() {
        on("GET", "xixo.example.com/.well-known/oauth-protected-resource") { _ in
            (200, ["resource": "https://xixo.example.com/mcp", "authorization_servers": ["https://id.example.com"],
                   "scopes_supported": ["xixo:catalog:read", "xixo:catalog:write"]])
        }
        on("GET", "id.example.com/.well-known/openid-configuration") { _ in
            (200, ["issuer": "https://id.example.com", "authorization_endpoint": "https://id.example.com/authorize",
                   "token_endpoint": "https://id.example.com/token", "registration_endpoint": "https://id.example.com/register",
                   "revocation_endpoint": "https://id.example.com/revoke", "jwks_uri": "https://id.example.com/jwks",
                   "authorization_response_iss_parameter_supported": true])
        }
        on("GET", "id.example.com/jwks") { _ in (200, ["keys": [Self.jwk]]) }
        on("POST", "id.example.com/register") { _ in
            (201, ["client_id": "client-1", "registration_access_token": "reg-1",
                   "registration_client_uri": "https://id.example.com/register/client-1"])
        }
        on("DELETE", "id.example.com/register/client-1") { _ in (204, Data()) }
    }

    func on(_ method: String, _ hostAndPath: String, _ answer: @escaping Answer) {
        lock.withLock { answers["\(method) \(hostAndPath)"] = answer }
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        let key = "\(request.httpMethod ?? "GET") \(url.host ?? "")\(url.path)"
        let answer = lock.withLock { () -> Answer? in
            seen.append(request)
            return answers[key]
        }

        guard let answer else { return (Data(), HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!) }

        let (status, body) = try answer(request)
        let data: Data
        if let raw = body as? Data {
            data = raw
        } else {
            data = try JSONSerialization.data(withJSONObject: body)
        }
        return (data, HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!)
    }

    func requests(to path: String) -> [URLRequest] {
        lock.withLock { seen.filter { $0.url?.path == path } }
    }

    static let key = P256.Signing.PrivateKey()

    static var jwk: [String: String] {
        let point = key.publicKey.x963Representation
        return ["kty": "EC", "crv": "P-256", "kid": "fake", "alg": "ES256",
                "x": base64url(point.subdata(in: 1..<33)), "y": base64url(point.subdata(in: 33..<65))]
    }

    static func idToken(nonce: String, subject: String = "ada") -> String {
        let now = Int(Date.now.timeIntervalSince1970)
        let header = ["alg": "ES256", "kid": "fake", "typ": "JWT"]
        let claims: [String: Any] = ["iss": "https://id.example.com", "aud": "client-1", "sub": subject, "name": "Ada Lovelace",
                                     "nonce": nonce, "iat": now, "exp": now + 3600]
        let signing = "\(base64url(try! JSONSerialization.data(withJSONObject: header))).\(base64url(try! JSONSerialization.data(withJSONObject: claims)))"

        return "\(signing).\(base64url(try! key.signature(for: Data(signing.utf8)).rawRepresentation))"
    }

    static func base64url(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func json(_ request: URLRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any] ?? [:]
    }

    static func form(_ request: URLRequest) -> [String: String] {
        var components = URLComponents()
        components.percentEncodedQuery = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        return Dictionary((components.queryItems ?? []).map { ($0.name, $0.value ?? "") }, uniquingKeysWith: { first, _ in first })
    }
}

extension Account {
    static func example(expiresIn: TimeInterval = 3600) -> Account {
        Account(
            issuer: Issuer(issuer: URL(string: "https://id.example.com")!,
                           authorizationEndpoint: URL(string: "https://id.example.com/authorize")!,
                           tokenEndpoint: URL(string: "https://id.example.com/token")!,
                           registrationEndpoint: URL(string: "https://id.example.com/register")!,
                           revocationEndpoint: URL(string: "https://id.example.com/revoke")!),
            client: Client(clientId: "client-1", registrationAccessToken: "reg-1",
                           registrationClientUri: URL(string: "https://id.example.com/register/client-1")),
            scopes: ["openid", "offline_access", "xixo:catalog:read"],
            resource: URL(string: "https://xixo.example.com/mcp"),
            tokens: Tokens(accessToken: "access-1", refreshToken: "refresh-1", expiresAt: Date(timeIntervalSinceNow: expiresIn))
        )
    }
}

extension Connection {
    static func example(_ fake: Fake, vaults: Vaults = .memory(), expiresIn: TimeInterval = 3600) -> Connection {
        Connection(origin: fake.xixo, session: Session(account: .example(expiresIn: expiresIn), transport: fake, vault: vaults.masks), vaults: vaults)
    }
}
