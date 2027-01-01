import Foundation
import Masks
import Testing
@testable import XixoKit

@Suite struct SignInTests {
    func offeringPasses(_ fake: Fake, at address: String = "https://xixo.example.com") {
        fake.on("GET", "xixo.example.com/.well-known/oauth-protected-resource") { _ in
            (200, ["resource": "https://xixo.example.com/mcp", "authorization_servers": ["https://id.example.com"],
                   "scopes_supported": ["xixo:catalog:read"], "pass_endpoint": "\(address)/passes"])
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

    @Test func aTokenTiedWhileAskingIsNeverSentAsABearer() async throws {
        let fake = Fake()
        offeringPasses(fake)
        let connection = Connection.example(fake, expiresIn: 5)
        await connection.protect(transport: fake)

        #expect(try await connection.authorization(for: "POST", "/uploads") == "Pass p-1")
    }

    @Test func anAddressOtherThanTheOneXixoNamesKeepsTheBearerToken() async throws {
        let fake = Fake()
        offeringPasses(fake, at: "https://elsewhere.example.com")
        let connection = Connection.example(fake, expiresIn: 5)
        await connection.protect(transport: fake)
        _ = try? await connection.session.accessToken()

        #expect(fake.requests(to: "/token")[0].value(forHTTPHeaderField: "DPoP") == nil)
        #expect(try await !SignIn(transport: fake).find(address: "xixo.example.com").offersPasses)
    }

    @Test func originsMatchWithoutRegardToCaseOrTheUsualPort() {
        let same = { SignIn.sameOrigin(URL(string: $0)!, URL(string: $1)!) }
        #expect(same("https://xixo.example.com/passes", "https://XIXO.example.com:443"))
        #expect(!same("https://xixo.example.com", "http://xixo.example.com"))
        #expect(!same("http://xixo.example.com:8180", "http://xixo.example.com"))
        #expect(!same("https://xixo.example.com", "https://192.168.1.5"))
    }

    @Test func aStoppedSyncSaysWhy() {
        #expect(URLError(.timedOut).syncStopped == "xixo did not answer. Syncing tries it again.")
        #expect(XixoError.unexpectedStatus(403, "insufficient_scope").syncStopped.hasPrefix("This account cannot add files"))
        #expect(MasksError.deviceKeyUnavailable.syncStopped == MasksError.deviceKeyUnavailable.localizedDescription)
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

@Suite struct ServiceTests {
    func service(_ fake: Fake, tenants: String = "https://{tenant}.xixo.example.com") {
        fake.on("GET", "xixo.example.com/.well-known/xixo") { _ in (200, ["issuer": "https://id.example.com", "tenant_origin": tenants]) }
    }

    func answering(_ fake: Fake, _ keys: String...) {
        for key in keys {
            fake.on("GET", "\(key).xixo.example.com/.well-known/oauth-protected-resource") { _ in
                (200, ["resource": "https://\(key).xixo.example.com/mcp", "authorization_servers": ["https://id.example.com"]])
            }
        }
    }

    @Test func anAddressThatServesManyTenantsNamesItsMasksAndWhereEachOneAnswers() async throws {
        let fake = Fake()
        service(fake)

        let found = try #require(await SignIn(transport: fake).service(address: "xixo.example.com"))

        #expect(found.issuer.absoluteString == "https://id.example.com")
        #expect(found.username == nil)
        #expect(found.address(of: SignIn.Place(key: "acme", name: "Acme")) == "https://acme.xixo.example.com")
    }

    @Test func aServiceThatNamesItsOwnAddressAsAResourceIsSignedInToOnce() async throws {
        let fake = Fake()
        fake.on("GET", "xixo.example.com/.well-known/xixo") { _ in
            (200, ["issuer": "https://id.example.com", "tenant_origin": "https://{tenant}.xixo.example.com",
                   "resource": "https://xixo.example.com/mcp", "scopes_supported": ["xixo:catalog:read", "xixo:settings:admin"]])
        }

        let found = try #require(await SignIn(transport: fake).service(address: "xixo.example.com"))

        #expect(found.resource?.absoluteString == "https://xixo.example.com/mcp")
        #expect(found.scopes == ["openid", "profile", "email", "offline_access", "memberships", "xixo:catalog:read",
                                 "xixo:settings:read", "xixo:settings:write"])
    }

    @Test func aServiceWhoseResourceIsSomewhereElseIsSignedInToTheOldWay() async throws {
        let fake = Fake()
        fake.on("GET", "xixo.example.com/.well-known/xixo") { _ in
            (200, ["issuer": "https://id.example.com", "tenant_origin": "https://{tenant}.xixo.example.com",
                   "resource": "https://other.example.com/mcp", "scopes_supported": ["xixo:catalog:read"]])
        }

        #expect(try #require(await SignIn(transport: fake).service(address: "xixo.example.com")).resource == nil)
    }

    @Test func aServiceThatNamesNoResourceIsSignedInToTheOldWay() async throws {
        let fake = Fake()
        service(fake)

        #expect(try #require(await SignIn(transport: fake).service(address: "xixo.example.com")).resource == nil)
    }

    @Test func oneXixoIsNotAService() async {
        #expect(await SignIn(transport: Fake()).service(address: "xixo.example.com") == nil)
    }

    @Test func aServiceThatPutsItsTenantsSomewhereElseIsRefused() async {
        for elsewhere in ["https://{tenant}.other.example.com", "https://other.example.com/{tenant}", "http://{tenant}.xixo.example.com",
                          "https://{tenant}.xixo.example.com.other.example.com", "https://other.example.com"] {
            let fake = Fake()
            service(fake, tenants: elsewhere)

            #expect(await SignIn(transport: fake).service(address: "xixo.example.com") == nil, "\(elsewhere)")
        }
    }

    @Test func theTenantsAPersonBelongsToComeFromTheirMasksAccount() async throws {
        let fake = Fake()
        service(fake)
        answering(fake, "acme", "globex")
        fake.on("GET", "id.example.com/.well-known/openid-configuration") { _ in
            (200, ["issuer": "https://id.example.com", "authorization_endpoint": "https://id.example.com/authorize",
                   "token_endpoint": "https://id.example.com/token", "userinfo_endpoint": "https://id.example.com/userinfo"])
        }
        fake.on("GET", "id.example.com/userinfo") { request in
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer listing")
            return (200, ["sub": "ada", "orgs": [["id": "1", "key": "acme", "name": "Acme", "role": "owner"],
                                                 ["id": "2", "key": "globex", "name": "Globex", "role": "member"]]])
        }
        let finder = SignIn(transport: fake)
        let found = try #require(await finder.service(address: "xixo.example.com"))

        let places = try await finder.places(in: found, accessToken: "listing")

        #expect(places.map(\.key) == ["acme", "globex"])
        #expect(places.map(\.name) == ["Acme", "Globex"])
    }

@Test func aSignedInSessionListsItsTenantsWithItsOwnToken() async throws {
        let fake = Fake()
        service(fake)
        answering(fake, "acme", "globex")
        fake.on("GET", "id.example.com/.well-known/openid-configuration") { _ in
            (200, ["issuer": "https://id.example.com", "authorization_endpoint": "https://id.example.com/authorize",
                   "token_endpoint": "https://id.example.com/token", "userinfo_endpoint": "https://id.example.com/userinfo"])
        }
        fake.on("GET", "id.example.com/userinfo") { request in
            #expect(request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer ") == true)
            return (200, ["sub": "ada", "orgs": [["id": "1", "key": "acme", "name": "Acme", "role": "owner"],
                                                 ["id": "2", "key": "globex", "name": "Globex", "role": "member"]]])
        }
        let finder = SignIn(transport: fake)
        let found = try #require(await finder.service(address: "xixo.example.com"))
        let vault = MemoryVault()
    
        let places = try await finder.places(in: found, session: Session(account: .example(), transport: fake, vault: vault))
    
        #expect(places.map(\.key) == ["acme", "globex"])
    }

    @Test func aSignedInSessionListsItsInvitations() async throws {
        let fake = Fake()
        service(fake)
        fake.on("GET", "id.example.com/.well-known/openid-configuration") { _ in
            (200, ["issuer": "https://id.example.com", "authorization_endpoint": "https://id.example.com/authorize",
                   "token_endpoint": "https://id.example.com/token", "userinfo_endpoint": "https://id.example.com/userinfo"])
        }
        fake.on("GET", "id.example.com/userinfo") { _ in
            (200, ["sub": "ada", "orgs": [], "org_invitations": [["id": "3", "key": "initech", "name": "Initech", "role": "owner"]]])
        }
        let finder = SignIn(transport: fake)
        let found = try #require(await finder.service(address: "xixo.example.com"))
    
        let invited = try await finder.invitations(in: found, session: Session(account: .example(), transport: fake, vault: MemoryVault()))
    
        #expect(invited.map(\.name) == ["Initech"])
    }

    @Test func aSignedInSessionCreatesAXixoAtTheFrontDoor() async throws {
        let fake = Fake()
        fake.on("GET", "xixo.example.com/.well-known/xixo") { _ in
            (200, ["issuer": "https://id.example.com", "tenant_origin": "https://{tenant}.xixo.example.com",
                   "founding": "invite", "founding_endpoint": "https://xixo.example.com/xixos"])
        }
        fake.on("POST", "xixo.example.com/xixos") { request in
            #expect(request.value(forHTTPHeaderField: "Authorization")?.hasPrefix("Bearer ") == true)
            let sent = try? JSONSerialization.jsonObject(with: request.httpBody ?? Data()) as? [String: String]
            if sent?["code"] != "ABCD-EFGH-JKMN" {
                return (422, ["error": "invalid-code", "error_description": "That invite code is not valid."])
            }
            return (201, ["key": sent?["name"] ?? "", "name": "Ada", "url": "https://ada.xixo.example.com"])
        }
        let finder = SignIn(transport: fake)
        let found = try #require(await finder.service(address: "xixo.example.com"))
        let session = Session(account: .example(), transport: fake, vault: MemoryVault())

        #expect(found.founds && found.asksForCode)
        #expect(try await finder.found(name: "ada", code: "ABCD-EFGH-JKMN", in: found, session: session) == SignIn.Place(key: "ada", name: "Ada"))
        await #expect(throws: XixoError.foundingRefused("That invite code is not valid.")) {
            try await finder.found(name: "ada", code: "nope", in: found, session: session)
        }
    }

    @Test func aFoundingEndpointAtAnotherAddressIsIgnored() async throws {
        let fake = Fake()
        fake.on("GET", "xixo.example.com/.well-known/xixo") { _ in
            (200, ["issuer": "https://id.example.com", "tenant_origin": "https://{tenant}.xixo.example.com",
                   "founding": "open", "founding_endpoint": "https://elsewhere.example.com/xixos"])
        }
        let found = try #require(await SignIn(transport: fake).service(address: "xixo.example.com"))

        #expect(!found.founds)
    }

    @Test func anOrganizationWithNoXixoIsLeftOut() async throws {
        let fake = Fake()
        service(fake)
        answering(fake, "acme")
        let finder = SignIn(transport: fake)
        let found = try #require(await finder.service(address: "xixo.example.com"))

        let served = await finder.served([SignIn.Place(key: "billing", name: "Billing"), SignIn.Place(key: "acme", name: "Acme")], in: found)

        #expect(served.map(\.key) == ["acme"])
    }
}
