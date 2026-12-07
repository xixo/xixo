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
