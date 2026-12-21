import Foundation
import Testing
@testable import XixoKit

struct WebAddressTests {
    @Test func anAddressOpensAsItIs() {
        #expect(WebAddress.url(for: "https://example.com/a?b=1")?.absoluteString == "https://example.com/a?b=1")
        #expect(WebAddress.url(for: " http://example.com ")?.absoluteString == "http://example.com")
    }

    @Test func aBareNameOpensOverHTTPS() {
        #expect(WebAddress.url(for: "example.com")?.absoluteString == "https://example.com")
        #expect(WebAddress.url(for: "example.com/docs/start")?.absoluteString == "https://example.com/docs/start")
        #expect(WebAddress.url(for: "localhost:3000")?.absoluteString == "https://localhost:3000")
    }

    @Test func anythingElseIsSearchedFor() {
        #expect(WebAddress.url(for: "swift concurrency")?.absoluteString == "https://duckduckgo.com/?q=swift%20concurrency")
        #expect(WebAddress.url(for: "weather")?.absoluteString == "https://duckduckgo.com/?q=weather")
        #expect(WebAddress.url(for: "what is 3.5 x 2")?.host() == "duckduckgo.com")
        #expect(WebAddress.url(for: "file:///etc/hosts")?.host() == "duckduckgo.com")
        #expect(WebAddress.url(for: "javascript:alert(1)")?.host() == "duckduckgo.com")
    }

    @Test func nothingTypedOpensNothing() {
        #expect(WebAddress.url(for: "   ") == nil)
    }

    @Test func aPageIsShownByItsSite() {
        #expect(WebAddress.shown(URL(string: "https://www.example.com/a")) == "example.com")
        #expect(WebAddress.shown(nil) == "")
    }
}
