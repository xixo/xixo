import Foundation
import Masks
import Testing
@testable import XixoKit

@Suite struct SignInTests {
    func offeringPasses(_ fake: Fake) {
        fake.on("GET", "xixo.example.com/.well-known/oauth-protected-resource") { _ in
            (200, ["resource": "https://xixo.example.com/mcp", "authorization_servers": ["https://id.example.com"],
                   "scopes_supported": ["xixo:catalog:read"], "pass_endpoint": "https://xixo.example.com/passes"])
        }
        fake.on("GET", "id.example.com/.well-known/openid-configuration") { _ in
            (200, ["issuer": "https://id.example.com", "authorization_endpoint": "https://id.example.com/authorize",
                   "token_endpoint": "https://id.example.com/token", "dpop_signing_alg_values_supported": ["ES256"]])
        }
        fake.on("POST", "id.example.com/token") { _ in
            (200, ["access_token": "access-2", "refresh_token": "refresh-2", "expires_in": 900, "token_type": "DPoP"])
        }
        fake.on("POST", "xixo.example.com/passes") { _ in (201, ["authorization": "Pass p-1", "expires_at": "2026-12-20T00:00:00Z"]) }
    }

    @Test func findingAnAddressNamesItsMasksAndEveryScopeAndTheSettingsOnes() async throws {
        let fake = Fake()

        let found = try await SignIn(transport: fake).find(address: "xixo.example.com")

        #expect(found.origin.absoluteString == "https://xixo.example.com")
        #expect(found.issuer.absoluteString == "https://id.example.com")
        #expect(found.resource.resource.absoluteString == "https://xixo.example.com/mcp")
        #expect(found.scopes == ["openid", "profile", "email", "offline_access", "xixo:catalog:read", "xixo:catalog:write",
                                 "xixo:settings:read", "xixo:settings:write"])
        #expect(!found.offersPasses)
    }

    @Test func anAddressThatIsNotAXixoSaysSo() async {
        let origin = URL(string: "https://nothing.example.com")!

        await #expect(throws: XixoError.notXixo(origin)) {
            try await SignIn(transport: Fake()).find(address: "nothing.example.com")
        }
    }

    @Test func anOpenedConnectionIsRestored() async throws {
        let fake = Fake()
        let vaults = Vaults.memory()
        let found = try await SignIn(transport: fake).find(address: "xixo.example.com")
        let account = Account.example()
        try account.store(in: vaults.masks)

        let opened = try Connection.open(found, session: Session(account: account, transport: fake, vault: vaults.masks), vaults: vaults)

        #expect(opened.origin == fake.xixo)
        #expect(Connection.restore(transport: fake, vaults: vaults)?.origin == fake.xixo)
    }

    @Test func aXixoWithoutPassesKeepsTheBearerToken() async throws {
        let fake = Fake()
        let connection = Connection.example(fake)

        await connection.protect(transport: fake)

        #expect(try await connection.authorization(for: "GET", "/references/1/content") == "Bearer access-1")
        #expect(fake.requests(to: "/token").isEmpty)
    }

    @Test func aXixoWithPassesTiesTheSignInToThisDeviceAndAsksForAPass() async throws {
        let fake = Fake()
        offeringPasses(fake)
        let connection = Connection.example(fake, expiresIn: 5)

        await connection.protect(transport: fake)
        _ = try await connection.session.accessToken()
        let authorization = try await connection.authorization(for: "GET", "references/1/content?v=2")

        let asked = fake.requests(to: "/passes")[0]
        #expect(authorization == "Pass p-1")
        #expect(Fake.json(asked)["path"] as? String == "/references/1/content")
        #expect(Fake.json(asked)["method"] as? String == "GET")
        #expect(asked.value(forHTTPHeaderField: "Authorization") == "DPoP access-2")
        #expect(asked.value(forHTTPHeaderField: "DPoP") != nil)
    }

    @Test func aRefusedPassIsAnError() async throws {
        let fake = Fake()
        offeringPasses(fake)
        fake.on("POST", "xixo.example.com/passes") { _ in (422, ["error": "a pass does not open GET /graphql"]) }
        let connection = Connection.example(fake, expiresIn: 5)
        await connection.protect(transport: fake)
        _ = try await connection.session.accessToken()

        await #expect(throws: XixoError.unexpectedStatus(422, "a pass does not open GET /graphql")) {
            try await connection.authorization(for: "GET", "/graphql")
        }
    }

    @Test func aConnectionWithoutAnOriginOrAnAccountIsNotRestored() throws {
        let fake = Fake()
        let halfway = Vaults.memory()
        try Account.example().store(in: halfway.masks)

        #expect(Connection.restore(transport: fake, vaults: halfway) == nil)
        #expect(try halfway.masks.read() == nil)
        #expect(Connection.restore(transport: fake, vaults: .memory()) == nil)
    }
}
