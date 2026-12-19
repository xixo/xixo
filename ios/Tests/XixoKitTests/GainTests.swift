import CryptoKit
import Foundation
import Masks
import Testing
@testable import XixoKit

final class SoftwareApprover: Approver, @unchecked Sendable {
    private(set) var key: P256.Signing.PrivateKey?

    var publicKey: Data? { key?.publicKey.x963Representation }

    func make() throws -> Data {
        let made = P256.Signing.PrivateKey()
        key = made
        return made.publicKey.x963Representation
    }

    func sign(_ message: Data, reason: String) async throws -> Data {
        try key!.signature(for: message).rawRepresentation
    }

    func forget() { key = nil }
}

final class Pages: @unchecked Sendable {
    var opened: [Upgrade] = []
}

@Suite struct GainTests {
    let admin = SignIn.administratorScope

    func connection(_ fake: Fake, approver: SoftwareApprover = SoftwareApprover(), approves: Bool = false) -> Connection {
        fake.on("PUT", "id.example.com/register/client-1") { request in (200, ["client_id": "client-1", "scope": Fake.json(request)["scope"]!]) }
        fake.on("POST", "id.example.com/session_transfer") { _ in (200, ["session_transfer_token": "transfer-1"]) }
        fake.on("POST", "id.example.com/revoke") { _ in (200, [:] as [String: Any]) }
        fake.on("POST", "id.example.com/approval_keys") { _ in (201, ["key_id": "k"]) }

        let known = Account.example()
        let issuer = Issuer(issuer: known.issuer.issuer, authorizationEndpoint: known.issuer.authorizationEndpoint, tokenEndpoint: known.issuer.tokenEndpoint,
                            registrationEndpoint: known.issuer.registrationEndpoint, revocationEndpoint: known.issuer.revocationEndpoint,
                            jwksUri: URL(string: "https://id.example.com/jwks"),
                            approvalKeyEndpoint: approves ? URL(string: "https://id.example.com/approval_keys") : nil)
        let account = Account(issuer: issuer, client: known.client, scopes: known.scopes + (approves ? ["masks:approve"] : []), resource: known.resource,
                              tokens: Tokens(accessToken: "access-1", refreshToken: "refresh-1", scope: approves ? "openid masks:approve" : "openid",
                                             expiresAt: .distantFuture),
                              person: Person(subject: "ada"))
        let vaults = Vaults.memory()
        return Connection(origin: fake.xixo, session: Session(account: account, transport: fake, vault: vaults.masks, approver: approver), vaults: vaults)
    }

    func answering(_ fake: Fake, _ pages: Pages, granting scope: String) -> @Sendable (Upgrade) async throws -> URL {
        { upgrade in
            pages.opened.append(upgrade)
            fake.on("POST", "id.example.com/token") { _ in
                (200, ["access_token": "access-9", "refresh_token": "refresh-9", "expires_in": 900, "scope": scope,
                       "id_token": Fake.idToken(nonce: upgrade.pending.nonce)])
            }
            return URL(string: "xixo://oauth/callback?code=code-1&state=\(upgrade.pending.state)&iss=https://id.example.com")!
        }
    }

    @Test func aPermissionIsAddedWithoutSigningOut() async throws {
        let fake = Fake()
        let pages = Pages()
        let connection = connection(fake)

        try await connection.gain([admin], reason: "Continue", approvals: false, present: answering(fake, pages, granting: "openid \(admin)"))

        #expect(pages.opened.count == 1)
        #expect(pages.opened[0].carriesSession)
        #expect(await connection.session.holds([admin]))
        #expect(!fake.seen.contains { $0.httpMethod == "DELETE" })
        #expect(fake.requests(to: "/register").isEmpty)
    }

    @Test func anAccountWithoutThePermissionSaysSoAndStaysSignedIn() async throws {
        let fake = Fake()
        let connection = connection(fake)

        await #expect(throws: MasksError.scopesRefused([admin])) {
            try await connection.gain([admin], reason: "Continue", approvals: false, present: answering(fake, Pages(), granting: "openid"))
        }
        #expect(try await connection.session.accessToken() == "access-9")
    }

    @Test func aKeyAddsThePermissionWithoutAPage() async throws {
        let fake = Fake()
        let pages = Pages()
        let connection = connection(fake, approves: true)
        try await connection.session.enrollApproval(reason: "Approve")
        fake.on("POST", "id.example.com/token") { [admin] _ in
            (200, ["access_token": "access-9", "refresh_token": "refresh-9", "expires_in": 900, "scope": "openid masks:approve \(admin)"])
        }

        try await connection.gain([admin], reason: "Continue", approvals: true, present: answering(fake, pages, granting: ""))

        #expect(pages.opened.isEmpty)
        #expect(await connection.session.holds([admin]))
    }

    @Test func aKeyMasksNoLongerKnowsOpensThePageInstead() async throws {
        let fake = Fake()
        let pages = Pages()
        let connection = connection(fake, approves: true)
        try await connection.session.enrollApproval(reason: "Approve")
        fake.on("POST", "id.example.com/token") { _ in (400, ["error": "invalid_grant", "error_description": "no key"]) }

        try await connection.gain([admin], reason: "Continue", approvals: false, present: answering(fake, pages, granting: "openid \(admin)"))

        #expect(pages.opened.count == 1)
        #expect(await connection.session.holds([admin]))
    }
}
