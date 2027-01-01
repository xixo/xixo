import Foundation
import Masks
import Testing
@testable import XixoKit

@Suite struct RosterTests {
    func signedIn(_ vaults: Vaults, at origin: String, token: String = "first") throws {
        try vaults.masks.write(Data(token.utf8))
        try vaults.origin.write(try Masks.JSON.encoder.encode(Site(origin: URL(string: origin)!)))
    }

    @Test func aParkedSignInLeavesRoomForAnotherAndComesBackWhole() throws {
        let vaults = Vaults.memory()
        let roster = Roster(vaults: vaults)
        try signedIn(vaults, at: "https://home.example.com", token: "home")

        try roster.park(person: "Ada")

        #expect(try vaults.masks.read() == nil)
        #expect(Connection.site(in: vaults) == nil)
        #expect(roster.parked.map(\.name) == ["home.example.com"])
        #expect(roster.parked.map(\.person) == ["Ada"])

        try signedIn(vaults, at: "https://acme.xixo.example.com", token: "hosted")
        let home = try #require(roster.parked.first)
        try roster.park()
        try roster.resume(home)

        #expect(try vaults.masks.read() == Data("home".utf8))
        #expect(Connection.site(in: vaults)?.origin == URL(string: "https://home.example.com")!)
        #expect(roster.parked.map(\.name) == ["acme.xixo.example.com"])
    }

    @Test func parkingWithNobodySignedInChangesNothing() throws {
        let vaults = Vaults.memory()

        try Roster(vaults: vaults).park()

        #expect(Roster(vaults: vaults).parked.isEmpty)
    }

    @Test func theSameXixoIsParkedOnce() throws {
        let vaults = Vaults.memory()
        let roster = Roster(vaults: vaults)
        try signedIn(vaults, at: "https://home.example.com", token: "old")
        try roster.park()
        let old = try #require(roster.parked.first)
        try signedIn(vaults, at: "https://home.example.com", token: "new")

        try roster.park()

        #expect(roster.parked.count == 1)
        #expect(try vaults.parked("masks \(old.id)").read() == nil)
        try roster.resume(try #require(roster.parked.first))
        #expect(try vaults.masks.read() == Data("new".utf8))
    }

    @Test func aSignInWhoseKeysAreGoneIsDroppedAndSaysSo() throws {
        let vaults = Vaults.memory()
        let roster = Roster(vaults: vaults)
        try signedIn(vaults, at: "https://home.example.com")
        try roster.park()
        let home = try #require(roster.parked.first)
        try vaults.parked("masks \(home.id)").erase()

        #expect(throws: XixoError.loginGone(home.origin)) { try roster.resume(home) }
        #expect(roster.parked.isEmpty)
    }

    @Test func aSiteNamesItsTenantAndTheOthersAPersonCanOpen() throws {
        let service = SignIn.Service(origin: URL(string: "https://xixo.example.com")!, username: nil, issuer: URL(string: "https://id.example.com")!,
                                     resource: nil, scopes: [], tenantOrigin: "https://{tenant}.xixo.example.com")
        let acme = SignIn.Place(key: "acme", name: "Acme"), globex = SignIn.Place(key: "globex", name: "Globex")

        let site = Site(origin: URL(string: "https://acme.xixo.example.com")!, service: service, places: [acme, globex])

        #expect(site.place == acme)
        #expect(site.others == [globex])
        #expect(try Masks.JSON.decoder.decode(Site.self, from: Masks.JSON.encoder.encode(site)) == site)
        #expect(Site(origin: URL(string: "https://home.example.com")!).others.isEmpty)
    }

    @Test func aSiteSavedBeforeTenantsWereKeptStillOpens() throws {
        let site = try Masks.JSON.decoder.decode(Site.self, from: Data(#"{"origin":"https://home.example.com"}"#.utf8))

        #expect(site.origin == URL(string: "https://home.example.com")!)
        #expect(site.service == nil)
    }
}
