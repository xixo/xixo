import Foundation
import Masks
import Testing
@testable import XixoKit

@Suite struct SignInTests {
    @Test func beginningFindsMasksBehindTheAddressAndRegistersForEveryScopeAndTheSettingsOnes() async throws {
        let fake = Fake()
        let signIn = SignIn(transport: fake, vaults: .memory())

        let pending = try await signIn.begin(address: "xixo.example.com", clientName: "xixo on iPhone")

        #expect(pending.origin.absoluteString == "https://xixo.example.com")
        #expect(pending.resource.resource.absoluteString == "https://xixo.example.com/mcp")
        #expect(pending.authorization.scopes == ["openid", "profile", "email", "offline_access", "xixo:catalog:read", "xixo:catalog:write",
                                                 "xixo:settings:read", "xixo:settings:write"])

        let registered = Fake.json(fake.requests(to: "/register")[0])
        #expect(registered["redirect_uris"] as? [String] == ["xixo://oauth/callback"])
        #expect(registered["token_endpoint_auth_method"] as? String == "none")

        let items = Dictionary(uniqueKeysWithValues: URLComponents(url: pending.url, resolvingAgainstBaseURL: false)!.queryItems!.map { ($0.name, $0.value ?? "") })
        #expect(pending.url.absoluteString.hasPrefix("https://id.example.com/authorize?"))
        #expect(items["resource"] == "https://xixo.example.com/mcp")
        #expect(items["scope"] == "openid profile email offline_access xixo:catalog:read xixo:catalog:write xixo:settings:read xixo:settings:write")
    }

    @Test func anAddressThatIsNotAXixoSaysSo() async {
        let fake = Fake()
        let origin = URL(string: "https://nothing.example.com")!

        await #expect(throws: XixoError.notXixo(origin)) {
            try await SignIn(transport: fake, vaults: .memory()).begin(address: "nothing.example.com", clientName: "xixo")
        }
        #expect(fake.requests(to: "/register").isEmpty)
    }

    @Test func finishingStoresTheOriginAndTheAccountAndOpensAConnection() async throws {
        let fake = Fake()
        let vaults = Vaults.memory()
        let signIn = SignIn(transport: fake, vaults: vaults)
        let pending = try await signIn.begin(address: "xixo.example.com", clientName: "xixo on iPhone")
        let nonce = pending.authorization.nonce
        fake.on("POST", "id.example.com/token") { _ in
            (200, ["access_token": "access-1", "refresh_token": "refresh-1", "expires_in": 900, "id_token": Fake.idToken(nonce: nonce)])
        }
        fake.on("POST", "xixo.example.com/graphql") { _ in (200, ["data": ["tenant": ["id": "1", "name": "Ada's", "subdomain": "ada"], "feeds": ["hasMore": false, "total": 0, "nodes": []]]]) }

        let connection = try await signIn.finish(pending, callback: URL(string: "xixo://oauth/callback?code=code-1&state=\(pending.authorization.state)&iss=https://id.example.com")!)

        #expect(connection.origin == fake.xixo)
        #expect(await connection.account().tokens.accessToken == "access-1")
        #expect(await connection.account().person?.shown == "Ada Lovelace")
        #expect(try Account.stored(in: vaults.masks)?.client.clientId == "client-1")

        let restored = Connection.restore(transport: fake, vaults: vaults)
        #expect(restored?.origin == fake.xixo)

        let result = try await connection.run(Operations.catalog, .init())
        #expect(result.tenant?.name == "Ada's")
    }

    @Test func abandoningUnregistersTheClient() async throws {
        let fake = Fake()
        let signIn = SignIn(transport: fake, vaults: .memory())
        let pending = try await signIn.begin(address: "xixo.example.com", clientName: "xixo on iPhone")

        await signIn.abandon(pending)

        #expect(fake.requests(to: "/register/client-1").count == 1)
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
