import Foundation
import Testing
@testable import XixoKit

@Suite struct AddressTests {
    @Test func aBareHostGetsHttps() throws {
        #expect(try Address.origin(from: "xixo.example.com").absoluteString == "https://xixo.example.com")
        #expect(try Address.origin(from: "  Xixo.Example.com/  ").absoluteString == "https://Xixo.Example.com")
    }

    @Test func aFullAddressKeepsItsSchemeAndPortAndLosesItsPath() throws {
        #expect(try Address.origin(from: "http://xixo.localhost:8180/items?x=1#top").absoluteString == "http://xixo.localhost:8180")
    }

    @Test func anythingElseIsRefused() {
        for typed in ["", "   ", "ftp://xixo.example.com", "not a host", "https://"] {
            #expect(throws: XixoError.invalidAddress(typed)) { try Address.origin(from: typed) }
        }
    }

    @Test func theDisplayFormIsTheHostAndPort() {
        #expect(Address.display(URL(string: "https://xixo.example.com")!) == "xixo.example.com")
        #expect(Address.display(URL(string: "http://xixo.localhost:8180")!) == "xixo.localhost:8180")
    }
}

@Suite struct XixoIDTests {
    @Test func aBareUsernameLivesOnXixoNetwork() throws {
        #expect(try Address.id(from: "ada") == XixoID(origin: Address.hosted, username: "ada"))
        #expect(try Address.id(from: " +ada ") == XixoID(origin: Address.hosted, username: "ada"))
        #expect(try Address.id(from: "@ada_l-2") == XixoID(origin: Address.hosted, username: "ada_l-2"))
    }

    @Test func aHostIsAServerOfItsOwn() throws {
        #expect(try Address.id(from: "jon.example.com") == XixoID(origin: URL(string: "https://jon.example.com")!, username: nil))
        #expect(try Address.id(from: "http://xixo.localhost:8180") == XixoID(origin: URL(string: "http://xixo.localhost:8180")!, username: nil))
        #expect(try Address.id(from: "localhost:8180") == XixoID(origin: URL(string: "https://localhost:8180")!, username: nil))
    }

    @Test func aHostWithAUsernameNamesBoth() throws {
        #expect(try Address.id(from: "jon.example.com/jon") == XixoID(origin: URL(string: "https://jon.example.com")!, username: "jon"))
        #expect(try Address.id(from: "https://jon.example.com/+jon.s/") == XixoID(origin: URL(string: "https://jon.example.com")!, username: "jon.s"))
    }

    @Test func anythingElseIsRefused() {
        for typed in ["", "ada lovelace", "jon.example.com/a/b", "ftp://x.example.com/ada", "/ada"] {
            #expect(throws: XixoError.self, "\(typed)") { try Address.id(from: typed) }
        }
    }
}
